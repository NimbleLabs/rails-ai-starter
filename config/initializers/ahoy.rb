# Ahoy is THE analytics tool for this app — visits + events in our own Postgres,
# no third-party SDK. See app/services/analytics.rb for the tracking helper and
# CLAUDE.md → "Analytics (Ahoy)".
class Ahoy::Store < Ahoy::DatabaseStore
  # Ahoy's bot detection would discard native-app traffic (iOS CFNetwork,
  # Android okhttp user agents). API requests are never bots we care about.
  def exclude?
    return true if tokenless_browser_request?
    return false if native_client_request?
    super
  end

  def track_visit(data)
    data[:user_id] ||= current_user_id
    super(data)
  end

  def track_event(data)
    data[:user_id] ||= current_user_id
    super(data)
  end

  private

  def native_client_request?
    request.present? && request.path.to_s.start_with?("/api/")
  end

  # When a browser keeps no cookies, ahoy.js has no visit to report against and
  # sends the word "null" as its visit and visitor tokens. Recording those would
  # pile every such stranger's page views onto one shared "null" visit.
  def tokenless_browser_request?
    request.present? && request.path.to_s.start_with?("/ahoy/") &&
      %w[null undefined].include?(request.params["visit_token"].to_s)
  end

  def current_user_id
    controller.current_user.id if controller.respond_to?(:current_user) && controller.current_user
  rescue
    nil
  end
end

# Enable the JS/API endpoints (/ahoy/visits, /ahoy/events) used by ahoy.js on
# the web and by Ahoy::Tracker(api: true) for mobile requests.
Ahoy.api = true

# Match the mobile client's visit TTL (mobile-app-starter/src/lib/visit.ts).
Ahoy.visit_duration = 30.minutes

# set to true for geocoding (and add the geocoder gem to your Gemfile)
Ahoy.geocode = false

# Not httponly: ahoy.js reads ahoy_visit and ahoy_visitor to send each page view
# against the visit the server started. Hidden from it, every browser's page
# views landed on one shared "null" visit. They're random analytics ids, not
# credentials; the session cookie stays httponly.
Ahoy.cookie_options = { same_site: :lax }
