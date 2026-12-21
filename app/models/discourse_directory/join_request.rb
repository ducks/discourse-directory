# frozen_string_literal: true

module DiscourseDirectory
  # A public request to list a person, their shop, or both. It publishes
  # nothing: staff approve it into inactive records or reject it, and either
  # way it is deleted, so the contact email is kept only while it waits.
  class JoinRequest < ActiveRecord::Base
    self.table_name = "discourse_directory_join_requests"

    MAX_PENDING = 200
    HANDLE_FORMAT = /\A[a-zA-Z0-9._]*\z/

    PERSON_FIELDS = %i[pronouns instagram_handle booking_url neighborhood_id image_upload_id].freeze
    SHOP_FIELDS = %i[
      shop_address
      shop_website_url
      shop_instagram_handle
      shop_accessibility_notes
      shop_image_upload_id
    ].freeze

    belongs_to :neighborhood, optional: true
    belongs_to :image_upload, class_name: "Upload", optional: true
    belongs_to :shop_image_upload, class_name: "Upload", optional: true
    has_many :upload_references, as: :target, dependent: :destroy

    validates :name, presence: true, length: { maximum: 200 }
    validates :contact_email, presence: true, length: { maximum: 500 }, email: true
    validates :instagram_handle, length: { maximum: 100 }, format: { with: HANDLE_FORMAT }
    validates :booking_url, length: { maximum: 2_000 }, url: true, allow_blank: true
    validates :pronouns, length: { maximum: 50 }
    validates :shop_name, length: { maximum: 200 }
    validates :shop_name, presence: true, if: :list_shop?
    validates :shop_address, length: { maximum: 500 }
    validates :shop_website_url, length: { maximum: 2_000 }, url: true, allow_blank: true
    validates :shop_instagram_handle, length: { maximum: 100 }, format: { with: HANDLE_FORMAT }
    validates :shop_accessibility_notes, length: { maximum: 1_000 }
    validates :message, length: { maximum: 2_000 }
    validate :lists_something

    before_validation :normalize_instagram_handles
    before_validation :discard_unlisted_details
    # Keeps the photos from being purged as unused while the request waits.
    after_save :reference_images,
               if: -> { saved_change_to_image_upload_id? || saved_change_to_shop_image_upload_id? }

    after_create_commit { Jobs.enqueue(Jobs::DiscourseDirectory::NotifyJoinRequest) }

    scope :oldest_first, -> { order(:created_at, :id) }

    def self.queue_full?
      count >= MAX_PENDING
    end

    def specializations
      Specialization.where(id: specialization_ids).ordered
    end

    def genders
      Gender.where(id: gender_ids).ordered
    end

    # A shop named like an existing one (case ignored). A person is linked to
    # it, and a shop listing reuses it rather than adding a duplicate.
    def matching_shop
      return if shop_name.blank?

      Shop.where("LOWER(name) = ?", shop_name.strip.downcase).first
    end

    def shop_accessibility
      Shop::ACCESSIBILITY_FEATURES.index_with { |feature| self["shop_#{feature}"] }
    end

    # Returns the person when one is listed, else the shop, for staff to
    # finish editing.
    def approve!
      transaction do
        shop = matching_shop || (create_shop! if list_shop?)
        entry = create_entry!(shop) if list_person?
        destroy!
        entry || shop
      end
    end

    private

    def create_shop!
      Shop.create!(
        name: shop_name.strip,
        address: shop_address,
        website_url: shop_website_url,
        instagram_handle: shop_instagram_handle,
        accessibility_notes: shop_accessibility_notes,
        image_upload: shop_image_upload,
        active: false,
        **shop_accessibility,
      )
    end

    def create_entry!(shop)
      Entry.create!(
        name:,
        pronouns: pronouns.strip,
        image_upload:,
        instagram_handle:,
        booking_url:,
        neighborhood:,
        active: false,
        specializations: specializations.to_a,
        genders: genders.to_a,
        shops: [shop].compact,
      )
    end

    def lists_something
      return if list_person? || list_shop?

      errors.add(:base, I18n.t("discourse_directory.join.list_nothing"))
    end

    # Details for a part not being listed are dropped, so nothing, such as a
    # gender, is kept from someone who did not ask to be listed with it.
    def discard_unlisted_details
      if !list_person?
        PERSON_FIELDS.each { |field| self[field] = self.class.column_defaults[field.to_s] }
        self.specialization_ids = []
        self.gender_ids = []
      end
      return if list_shop?

      SHOP_FIELDS.each { |field| self[field] = self.class.column_defaults[field.to_s] }
      Shop::ACCESSIBILITY_FEATURES.each { |feature| self["shop_#{feature}"] = nil }
    end

    def reference_images
      UploadReference.ensure_exist!(
        upload_ids: [image_upload_id, shop_image_upload_id].compact,
        target: self,
      )
    end

    def normalize_instagram_handles
      self.instagram_handle = instagram_handle.to_s.strip.delete_prefix("@")
      self.shop_instagram_handle = shop_instagram_handle.to_s.strip.delete_prefix("@")
    end
  end
end

# == Schema Information
#
# Table name: discourse_directory_join_requests
#
#  id                       :bigint           not null, primary key
#  booking_url              :string           default(""), not null
#  contact_email            :string           not null
#  gender_ids               :bigint           default([]), not null, is an Array
#  instagram_handle         :string           default(""), not null
#  ip_address               :inet
#  list_person              :boolean          default(TRUE), not null
#  list_shop                :boolean          default(FALSE), not null
#  message                  :text             default(""), not null
#  name                     :string           not null
#  pronouns                 :string           default(""), not null
#  shop_accessibility_notes :text             default(""), not null
#  shop_accessible_restroom :boolean
#  shop_address             :string           default(""), not null
#  shop_instagram_handle    :string           default(""), not null
#  shop_name                :string           default(""), not null
#  shop_parking             :boolean
#  shop_step_free_entrance  :boolean
#  shop_transit_nearby      :boolean
#  shop_website_url         :string           default(""), not null
#  specialization_ids       :bigint           default([]), not null, is an Array
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  image_upload_id          :bigint
#  neighborhood_id          :bigint
#  shop_image_upload_id     :bigint
#
# Indexes
#
#  idx_on_shop_image_upload_id_7534d59fb0                      (shop_image_upload_id)
#  index_discourse_directory_join_requests_on_created_at       (created_at)
#  index_discourse_directory_join_requests_on_image_upload_id  (image_upload_id)
#
# Foreign Keys
#
#  directory_join_requests_image_upload_fk       (image_upload_id => uploads.id) ON DELETE => nullify
#  directory_join_requests_neighborhood_fk       (neighborhood_id => discourse_directory_neighborhoods.id) ON DELETE => nullify
#  directory_join_requests_shop_image_upload_fk  (shop_image_upload_id => uploads.id) ON DELETE => nullify
#
