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
    validates :name, presence: true, length: { maximum: 200 }
    validates :booking_url,
              length: {
                maximum: 2_000
              },
              url: true,
              allow_blank: true

    before_save :cook_bio, if: :will_save_change_to_bio_raw?

    scope :active, -> { where(active: true) }
    scope :ordered, -> { order(:sort_order, :name, :id) }

    def slug
      Slug.for(name)
    end

    def all_neighborhoods
      ids = [
        neighborhood_id,
        *shops.active.filter_map(&:neighborhood_id)
      ].compact.uniq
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
