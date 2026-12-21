# frozen_string_literal: true

module DiscourseDirectory
  class Entry < ActiveRecord::Base
    self.table_name = "discourse_directory_entries"

    include InstagramSyncable

    belongs_to :neighborhood, optional: true
    belongs_to :image_upload, class_name: "Upload", optional: true
    has_many :entry_shops, dependent: :destroy
    has_many :shops, through: :entry_shops
    has_many :entry_specializations, dependent: :destroy
    has_many :specializations, through: :entry_specializations
    has_many :entry_genders, dependent: :destroy
    has_many :genders, through: :entry_genders
    validates :name, presence: true, length: { maximum: 200 }
    validates :booking_url, length: { maximum: 2_000 }, url: true, allow_blank: true

    before_save :cook_bio, if: :will_save_change_to_bio_raw?

    scope :active, -> { where(active: true) }
    scope :ordered, -> { order(:sort_order, :name, :id) }

    def slug
      Slug.for(name)
    end

    def all_neighborhoods
      ids = [neighborhood_id, *shops.active.filter_map(&:neighborhood_id)].compact.uniq
      Neighborhood.where(id: ids).ordered
    end

    def display_image_upload
      image_upload || super
    end

    private

    def directory_upload_ids
      [image_upload_id, *super].compact
    end

    def directory_upload_ids_changed?
      saved_change_to_image_upload_id? || super
    end

    def cook_bio
      self.bio_cooked = PrettyText.cook(bio_raw)
    end
  end
end

# == Schema Information
#
# Table name: discourse_directory_entries
#
#  id                        :bigint           not null, primary key
#  active                    :boolean          default(TRUE), not null
#  bio_cooked                :text             default(""), not null
#  bio_raw                   :text             default(""), not null
#  booking_url               :string           default(""), not null
#  instagram_bio             :text             default(""), not null
#  instagram_handle          :string           default(""), not null
#  instagram_profile_name    :string           default(""), not null
#  instagram_sync_error      :text             default(""), not null
#  instagram_sync_failures   :integer          default(0), not null
#  instagram_sync_retry_at   :datetime
#  instagram_synced_at       :datetime
#  name                      :string           not null
#  sort_order                :integer          default(0), not null
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  image_upload_id           :bigint
#  instagram_image_upload_id :bigint
#  neighborhood_id           :bigint
#
# Indexes
#
#  idx_on_active_sort_order_name_01b4413f78                        (active,sort_order,name)
#  index_discourse_directory_entries_on_image_upload_id            (image_upload_id)
#  index_discourse_directory_entries_on_instagram_image_upload_id  (instagram_image_upload_id)
#  index_discourse_directory_entries_on_neighborhood_id            (neighborhood_id)
#
# Foreign Keys
#
#  directory_entries_image_upload_fk      (image_upload_id => uploads.id) ON DELETE => nullify
#  directory_entries_instagram_upload_fk  (instagram_image_upload_id => uploads.id) ON DELETE => nullify
#  directory_entries_neighborhood_fk      (neighborhood_id => discourse_directory_neighborhoods.id) ON DELETE => nullify
#
