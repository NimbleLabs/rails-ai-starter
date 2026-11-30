# Bot protection for public forms, using reCAPTCHA Enterprise.
#
# Two rules shape this:
#
#   1. It is entirely optional. With no keys configured the widget is not
#      rendered and verification is skipped, so the starter works on a fresh
#      clone. `recaptcha_enabled?` is the single source of truth and is exposed
#      to views, so the form and the controller can never disagree about
#      whether a token should be present.
#   2. Only Google's verdict on the person turns them away. A missing token,
#      a low score or a token minted for another form is a rejection. Google
#      being unreachable, or answering with an error about our own setup (a
#      wrong key, the API switched off), lets the request through and goes on
#      the dashboard's error list: a reader writing to us shouldn't pay for
#      our outage or our typo.
module RecaptchaProtection
  extend ActiveSupport::Concern

  # Enterprise returns a risk score from 0.0 (almost certainly a bot) to 1.0.
  # 0.5 is Google's documented starting point; tune per action with real data.
  DEFAULT_MINIMUM_SCORE = 0.5

  included do
    helper_method :recaptcha_enabled?
  end

  # True only when every piece needed to render *and* verify is present.
  def recaptcha_enabled?
    config = Recaptcha.configuration
    config.site_key.present? &&
      config.enterprise &&
      config.enterprise_api_key.present? &&
      config.enterprise_project_id.present?
  end

  # Verify the token for `action`, or return true when reCAPTCHA is switched off.
  #
  #   return unless check_recaptcha(action: "signup", model: resource)
  #
  # `action` must match the action name the form rendered with, otherwise
  # Enterprise treats the assessment as invalid — that is what stops a token
  # minted on a cheap form being replayed against an expensive one.
  def check_recaptcha(action:, model: nil, minimum_score: DEFAULT_MINIMUM_SCORE)
    return true unless recaptcha_enabled?

    message = recaptcha_rejection_message
    return true if verify_recaptcha(action: action, model: model, minimum_score: minimum_score, message: message)

    # The gem says no in both cases, so tell them apart by the reply: a verdict
    # carries tokenProperties, a problem on Google's side or ours carries "error".
    error = recaptcha_reply&.to_h&.dig("error")
    return false unless error

    model&.errors&.delete(:base, message)
    report_recaptcha_trouble("Google refused the reCAPTCHA check (#{error['status'] || error['code']}): #{error['message']}", action)
    true
  rescue Recaptcha::RecaptchaError => e
    # Google didn't answer at all: a timeout or a network failure.
    report_recaptcha_trouble("Couldn't reach Google to check reCAPTCHA: #{e.message}", action)
    true
  end

  private

  # Shown with the form's other errors. A real person can land here (a VPN, a
  # privacy browser), so it says what to do next rather than accusing them.
  def recaptcha_rejection_message
    email = AppConfig.current.support_email
    base = "Our spam filter wasn’t sure that was a person. Please try again"
    email.present? ? "#{base}, or email #{email}." : "#{base}."
  end

  def report_recaptcha_trouble(message, action)
    key = Recaptcha.configuration.enterprise_api_key
    message = message.gsub(key, "[api key]") if key.present?
    Log.record(message, level: :error, source: "web", context: { recaptcha_action: action })
  end
end
