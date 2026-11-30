require "test_helper"

# How a person's browser gets counted: the server starts a visit when a page
# loads, and ahoy.js on that page reads the visit's cookie to send its page
# view against it (Ahoy::Visit.by_people counts visits with a page view).
class AhoyTrackingTest < ActionDispatch::IntegrationTest
  BROWSER = { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 " \
                              "(KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36" }.freeze

  setup do
    Ahoy::Event.delete_all
    Ahoy::Visit.delete_all
  end

  # What ahoy.js sends for trackView(): form fields, with the events as JSON.
  def page_view!(visit_token:, visitor_token:, page: "/")
    event = { name: Analytics::PAGE_VIEW, properties: { url: "http://www.example.com#{page}", page: page }, time: Time.current.to_f }
    post "/ahoy/events", params: { visit_token:, visitor_token:, events_json: [ event ].to_json }, headers: BROWSER
  end

  def set_cookie_for(name)
    Array(response.headers["Set-Cookie"]).flat_map { it.split("\n") }.find { it.start_with?("#{name}=") }
  end

  test "the page's script can read the visit cookies, so it can send page views against the visit" do
    get "/", headers: BROWSER

    %w[ahoy_visit ahoy_visitor].each do |name|
      cookie = set_cookie_for(name)
      assert cookie, "#{name} is set when a page loads"
      assert_no_match(/httponly/i, cookie, "ahoy.js can't read an httponly #{name}; page views then land on a shared \"null\" visit")
    end
  end

  test "a page view sent with the visit's own cookies lands on that visit and counts as a person" do
    get "/", headers: BROWSER
    visit = Ahoy::Visit.find_by!(visit_token: cookies[:ahoy_visit])

    page_view!(visit_token: cookies[:ahoy_visit], visitor_token: cookies[:ahoy_visitor], page: "/about")

    assert_equal [ Analytics::PAGE_VIEW ], visit.events.pluck(:name)
    assert_equal [ visit ], Ahoy::Visit.by_people.to_a
  end

  test "a page view from a browser without cookies isn't recorded on a shared visit" do
    assert_no_difference -> { Ahoy::Event.count } do
      page_view!(visit_token: "null", visitor_token: "null")
      page_view!(visit_token: "undefined", visitor_token: "undefined")
    end
    assert_not Ahoy::Visit.exists?(visit_token: %w[null undefined])
  end

  test "a page load alone doesn't count as a person: crawlers never send the page view" do
    get "/", headers: BROWSER

    assert_equal 1, Ahoy::Visit.count, "the server starts a visit for every page load"
    assert_empty Ahoy::Visit.by_people
  end
end
