# frozen_string_literal: true

module DiscourseDirectory
  class Entry < ActiveRecord::Base
    self.table_name = "discourse_directory_entries"

    belongs_to :neighborhood, optional: true
    belongs_to :image_upload, class_name: "Upload", optional: true
    has_many :entry_shops, dependent: :destroy
    has_many :shops, through: :entry_shops
    has_many :entry_specializations, dependent: :destroy
    has_many :specializations, through: :entry_specializations
    has_many :upload_references, as: :target, dependent: :destroy

    validates :name, presence: true, length: { maximum: 200 }
    validates :instagram_handle,
              length: {
                maximum: 100
              },
              format: {
                with: /\A[a-zA-Z0-9._]*\z/
              }
    validates :booking_url,
              length: {
                maximum: 2_000
              },
              url: true,
              allow_blank: true

    before_validation :normalize_instagram_handle
    before_save :cook_bio, if: :will_save_change_to_bio_raw?
    after_save :update_image_upload_reference,
               if: :saved_change_to_image_upload_id?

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

    def update_image_upload_reference
      UploadReference.ensure_exist!(upload_ids: [image_upload_id], target: self)
    end

    private

    def normalize_instagram_handle
      self.instagram_handle = instagram_handle.to_s.strip.delete_prefix("@")
    end

    def cook_bio
      self.bio_cooked = PrettyText.cook(bio_raw)
    end
  end
end
