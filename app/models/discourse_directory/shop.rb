# frozen_string_literal: true

module DiscourseDirectory
  class Shop < ActiveRecord::Base
    self.table_name = "discourse_directory_shops"

    include InstagramSyncable
    include StaffImage

    # Each is yes, no, or NULL for not checked. The filter only matches a yes.
    ACCESSIBILITY_FEATURES = %w[
      step_free_entrance
      accessible_restroom
      parking
      transit_nearby
    ].freeze

    belongs_to :neighborhood, optional: true
    belongs_to :district, optional: true
    has_many :entry_shops, dependent: :destroy
    has_many :entries, through: :entry_shops

    validates :name, presence: true, length: { maximum: 200 }
    validates :address, length: { maximum: 500 }
    validates :website_url, length: { maximum: 2_000 }, url: true, allow_blank: true
    validates :accessibility_notes, length: { maximum: 1_000 }
    validates :latitude,
              numericality: {
                greater_than_or_equal_to: -90,
                less_than_or_equal_to: 90,
              },
              allow_nil: true
    validates :longitude,
              numericality: {
                greater_than_or_equal_to: -180,
                less_than_or_equal_to: 180,
              },
              allow_nil: true

    before_save :cook_bio, if: :will_save_change_to_bio_raw?
    before_save :assign_district_from_address, if: :will_save_change_to_address?
    before_update :clear_stale_coordinates, if: :will_save_change_to_address?
    after_commit :enqueue_geocoding, if: :saved_change_to_address?

    scope :active, -> { where(active: true) }
    scope :ordered, -> { order(:sort_order, :name, :id) }

    def slug
      Slug.for(name)
    end

    def located?
      latitude.present? && longitude.present?
    end

    def accessibility_checked?
      accessibility_notes.present? || ACCESSIBILITY_FEATURES.any? { |feature| !self[feature].nil? }
    end

    # The district from the address (or picked by staff), else the one its
    # neighborhood is grouped under. Most cities' addresses name no district;
    # where they do, the address wins for neighborhoods that cross a line.
    def place_district
      district || neighborhood&.district
    end

    private

    # A new address decides the district from its prefix. One that names none
    # (E Burnside sits on Portland's dividing line) keeps the district staff
    # see on the form, as does a district staff pick in the same save.
    def assign_district_from_address
      return if will_save_change_to_district_id?

      district = District.for_address(address)
      self.district = district if district
    end

    def clear_stale_coordinates
      self.latitude = nil
      self.longitude = nil
      self.geocoding_error = ""
    end

    def enqueue_geocoding
      return if address.blank?

      Jobs.enqueue(::Jobs::DiscourseDirectory::GeocodeShop, shop_id: id, address: address)
    end

    def cook_bio
      self.bio_cooked = PrettyText.cook(bio_raw)
    end
  end
end

# == Schema Information
#
# Table name: discourse_directory_shops
#
#  id                        :bigint           not null, primary key
#  accessibility_notes       :text             default(""), not null
#  accessible_restroom       :boolean
#  active                    :boolean          default(TRUE), not null
#  address                   :string           default(""), not null
#  bio_cooked                :text             default(""), not null
#  bio_raw                   :text             default(""), not null
#  geocoding_error           :string           default(""), not null
#  instagram_bio             :text             default(""), not null
#  instagram_handle          :string           default(""), not null
#  instagram_profile_name    :string           default(""), not null
#  instagram_sync_error      :text             default(""), not null
#  instagram_sync_failures   :integer          default(0), not null
#  instagram_sync_retry_at   :datetime
#  instagram_synced_at       :datetime
#  latitude                  :decimal(10, 7)
#  longitude                 :decimal(10, 7)
#  name                      :string           not null
#  parking                   :boolean
#  sort_order                :integer          default(0), not null
#  step_free_entrance        :boolean
#  transit_nearby            :boolean
#  website_url               :string           default(""), not null
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  district_id               :bigint
#  image_upload_id           :bigint
#  instagram_image_upload_id :bigint
#  neighborhood_id           :bigint
#
# Indexes
#
#  idx_on_active_sort_order_name_6c5391f6e2                      (active,sort_order,name)
#  index_discourse_directory_shops_on_district_id                (district_id)
#  index_discourse_directory_shops_on_image_upload_id            (image_upload_id)
#  index_discourse_directory_shops_on_instagram_image_upload_id  (instagram_image_upload_id)
#  index_discourse_directory_shops_on_neighborhood_id            (neighborhood_id)
#
# Foreign Keys
#
#  directory_shops_district_fk          (district_id => discourse_directory_districts.id) ON DELETE => nullify
#  directory_shops_image_upload_fk      (image_upload_id => uploads.id) ON DELETE => nullify
#  directory_shops_instagram_upload_fk  (instagram_image_upload_id => uploads.id) ON DELETE => nullify
#  directory_shops_neighborhood_fk      (neighborhood_id => discourse_directory_neighborhoods.id) ON DELETE => nullify
#
