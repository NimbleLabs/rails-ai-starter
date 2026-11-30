require "test_helper"

class DashboardMetricsTest < ActiveSupport::TestCase
  setup do
    Ahoy::Event.delete_all
    Ahoy::Visit.delete_all
    Log.delete_all
  end

  # A visit by a person: their browser ran the page's JavaScript and sent a page
  # view. `browsed: false` is a crawler or scanner, which fetches without it.
  def visit!(started_at: Time.current, browsed: true, **attrs)
    visit = Ahoy::Visit.create!(
      {
        visit_token: SecureRandom.uuid,
        visitor_token: SecureRandom.uuid,
        started_at: started_at
      }.merge(attrs)
    )
    Ahoy::Event.create!(visit: visit, name: Analytics::PAGE_VIEW, time: started_at, properties: {}) if browsed
    visit
  end

  test "clamps the requested range" do
    assert_equal 1, DashboardMetrics.new(days: 0).days
    assert_equal 1, DashboardMetrics.new(days: -5).days
    assert_equal 1, DashboardMetrics.new(days: "not a number").days, "to_i turns junk into 0, which clamps to 1"
    assert_equal DashboardMetrics::MAX_DAYS, DashboardMetrics.new(days: 10_000).days
    assert_equal 30, DashboardMetrics.new(days: "30").days, "params arrive as strings"
  end

  test "counts visits, visitors and events in range" do
    token = SecureRandom.uuid
    visit!(visitor_token: token)
    visit!(visitor_token: token)
    visit!
    visit!(started_at: 90.days.ago)

    metrics = DashboardMetrics.new(days: 30).as_json

    assert_equal 3, metrics[:totals][:visits], "the 90-day-old visit is out of range"
    assert_equal 2, metrics[:totals][:visitors], "two visits share a visitor token"
  end

  test "counts today's visits separately" do
    visit!(started_at: Time.current)
    visit!(started_at: 3.days.ago)

    assert_equal 1, DashboardMetrics.new(days: 30).as_json[:totals][:visits_today]
  end

  test "visits_by_day is dense and covers the whole range" do
    visit!(started_at: 2.days.ago)

    series = DashboardMetrics.new(days: 7).as_json[:visits_by_day]

    assert_equal 7, series.size, "every day in the range should be present, zero-filled"
    assert_equal 1, series.sum { |point| point[:count] }
    assert series.all? { |point| point.key?(:date) && point.key?(:count) }
    assert_equal series.map { |p| p[:date] }.sort, series.map { |p| p[:date] }, "days must be in order"
  end

  test "the range ends today, and today's visits are on the chart" do
    visit!(started_at: Time.current)
    visit!(started_at: 6.days.ago)
    visit!(started_at: 7.days.ago)

    metrics = DashboardMetrics.new(days: 7).as_json
    series = metrics[:visits_by_day]

    assert_equal Date.current.iso8601, series.last[:date]
    assert_equal 1, series.last[:count]
    assert_equal 2, metrics[:totals][:visits], "seven days is today and the six before it"
    assert_equal 2, series.sum { |point| point[:count] }, "the chart and the total agree"
  end

  def event!(visit, name, time: Time.current)
    Ahoy::Event.create!(visit: visit, name: name, time: time, properties: {})
  end

  test "top actions are ranked, limited and labelled in plain English" do
    visit = visit!
    3.times { event!(visit, "app_opened") }
    event!(visit, "push_opened")

    top = DashboardMetrics.new(days: 30).as_json[:top_actions]

    assert_equal({ name: "app_opened", label: "Opened the app", count: 3 }, top.first)
    assert_equal "Opened a notification", top.second[:label]
    assert_operator top.size, :<=, DashboardMetrics::TOP_N
  end

  test "top actions stop at TOP_N" do
    visit = visit!
    (DashboardMetrics::TOP_N + 2).times { |i| event!(visit, "thing_#{i}_done") }

    assert_equal DashboardMetrics::TOP_N, DashboardMetrics.new(days: 30).as_json[:top_actions].size
  end

  test "page views are left out of actions and engagement" do
    browsed = visit!
    2.times { event!(browsed, Analytics::PAGE_VIEW) }
    acted = visit!
    event!(acted, Analytics::SIGN_UP)

    metrics = DashboardMetrics.new(days: 30).as_json

    assert_equal [ "sign_up" ], metrics[:top_actions].map { |row| row[:name] }
    assert_equal 1, metrics[:totals][:actions], "four page views and one sign-up is one action"
    assert_equal 1, metrics[:totals][:engaged_visits], "a visit that only loaded pages did nothing"
    assert_equal 2, metrics[:totals][:visits]
  end

  test "bots and scanners that never ran the page's JavaScript aren't counted" do
    visit!
    3.times { visit!(browsed: false, landing_page: "https://example.com/wp-login.php", referring_domain: "spam.example") }

    metrics = DashboardMetrics.new(days: 30).as_json

    assert_equal 1, metrics[:totals][:visits]
    assert_equal 1, metrics[:totals][:visitors]
    assert_equal 1, metrics[:totals][:visits_today]
    assert_equal 1, metrics[:visits_by_day].sum { |point| point[:count] }
    assert_empty metrics[:top_landing_pages].select { |row| row[:page].include?("wp-login") }
    assert_empty metrics[:top_referrers]
  end

  test "what a bot did isn't counted as an action" do
    person = visit!
    event!(person, Analytics::SIGN_UP)
    scanner = visit!(browsed: false)
    3.times { event!(scanner, Analytics::SIGN_UP) }
    event!(scanner, Analytics::SIGN_IN)

    metrics = DashboardMetrics.new(days: 30).as_json

    assert_equal [ { name: "sign_up", label: "Signed up", count: 1 } ], metrics[:top_actions]
    assert_equal 1, metrics[:totals][:actions]
    assert_equal 1, metrics[:totals][:engaged_visits]
  end

  test "admins aren't counted, even on visits when they weren't signed in" do
    admin_visitor = SecureRandom.uuid
    visit!(visitor_token: admin_visitor, user: users(:one))
    signed_out = visit!(visitor_token: admin_visitor)
    event!(signed_out, Analytics::SIGN_UP)
    visit!

    metrics = DashboardMetrics.new(days: 30).as_json

    assert_equal 1, metrics[:totals][:visits]
    assert_equal 0, metrics[:totals][:actions]
  end

  test "actions outside the range are not counted" do
    event!(visit!, Analytics::SIGN_IN, time: 45.days.ago)

    metrics = DashboardMetrics.new(days: 30).as_json

    assert_equal 0, metrics[:totals][:actions]
    assert_empty metrics[:top_actions]
  end

  test "landing pages are shortened to a path" do
    visit!(landing_page: "https://example.com/pricing?utm_source=x")

    page = DashboardMetrics.new(days: 30).as_json[:top_landing_pages].first
    assert_match "/pricing", page[:page]
    assert_not_includes page[:page], "https://example.com"
  end

  test "referrers exclude blanks" do
    visit!(referring_domain: "google.com")
    visit!(referring_domain: nil)
    visit!(referring_domain: "")

    referrers = DashboardMetrics.new(days: 30).as_json[:top_referrers]
    assert_equal [ { domain: "google.com", count: 1 } ], referrers
  end

  test "device types label missing values as unknown" do
    visit!(device_type: "mobile")
    visit!(device_type: nil)

    types = DashboardMetrics.new(days: 30).as_json[:device_types]
    assert_includes types.map { |row| row[:type] }, "unknown"
  end

  test "includes the unresolved log summary" do
    Log.record("boom", source: "web", level: :error)

    assert_equal 1, DashboardMetrics.new(days: 30).as_json[:logs][:unresolved]
  end

  test "returns zeroed numbers on an empty database rather than failing" do
    metrics = DashboardMetrics.new(days: 30).as_json

    assert_equal 0, metrics[:totals][:visits]
    assert_empty metrics[:top_actions]
    assert_equal 0, metrics[:totals][:actions]
    assert_empty metrics[:top_referrers]
    assert_equal 30, metrics[:visits_by_day].size
  end
end
