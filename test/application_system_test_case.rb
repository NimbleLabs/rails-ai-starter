require "test_helper"

# Between tests Capybara 3.40 clears cookies and storage with
# Storage.clearDataForOrigin(origin: "*"), which Chrome 158 rejects ("* is not a
# valid URL"), failing every system test. Clear the same things for the test
# server's own origin instead, which every Chrome accepts. Delete this once a
# Capybara release stops sending "*".
module ChromeStorageResetFix
  def execute_cdp(cmd, **params)
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    origin = Capybara.current_session.server&.base_url
    super(cmd, **params, origin: origin) if origin
  end
end
require "capybara/selenium/driver"
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageResetFix)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ]

  # Sign in without driving the login form — Warden's test helper puts the user
  # straight into the session, which keeps system tests about the thing under
  # test rather than about Devise.
  include Warden::Test::Helpers

  teardown { Warden.test_reset! }
end
