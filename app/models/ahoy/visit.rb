# == Schema Information
#
# Table name: ahoy_visits
#
#  id               :bigint           not null, primary key
#  app_version      :string
#  browser          :string
#  city             :string
#  country          :string
#  device_type      :string
#  ip               :string
#  landing_page     :text
#  latitude         :float
#  longitude        :float
#  os               :string
#  os_version       :string
#  platform         :string
#  referrer         :text
#  referring_domain :string
#  region           :string
#  started_at       :datetime
#  user_agent       :text
#  utm_campaign     :string
#  utm_content      :string
#  utm_medium       :string
#  utm_source       :string
#  utm_term         :string
#  visit_token      :string
#  visitor_token    :string
#  user_id          :bigint
#
# Indexes
#
#  index_ahoy_visits_on_user_id                       (user_id)
#  index_ahoy_visits_on_visit_token                   (visit_token) UNIQUE
#  index_ahoy_visits_on_visitor_token_and_started_at  (visitor_token,started_at)
#
class Ahoy::Visit < ApplicationRecord
  self.table_name = "ahoy_visits"

  has_many :events, class_name: "Ahoy::Event"
  belongs_to :user, optional: true

  # Visits by people: the one definition the admin dashboard (DashboardMetrics)
  # and NimbleHQ's numbers (TrafficReport) share. A visit counts when its
  # browser ran the page's JavaScript and sent a page view. Crawlers and
  # scanners fetch pages without running it, and on a new site they're nearly
  # every request. Admins never count: any visitor who has ever signed in as an
  # admin is left out, signed in or not.
  scope :by_people, -> {
    admin_visitors = unscoped.where(user_id: User.admin.select(:id)).where.not(visitor_token: nil).select(:visitor_token)
    where(id: Ahoy::Event.where(name: Analytics::PAGE_VIEW).select(:visit_id)).where.not(visitor_token: admin_visitors)
  }
end
