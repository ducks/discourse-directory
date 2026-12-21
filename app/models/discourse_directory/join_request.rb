# frozen_string_literal: true

module DiscourseDirectory
  # A public request to be listed. It publishes nothing: staff approve it
  # into an inactive entry or reject it, and either way it is deleted, so
  # the contact email is kept only while the request waits.
  class JoinRequest < ActiveRecord::Base
    self.table_name = "discourse_directory_join_requests"

    MAX_PENDING = 200

    belongs_to :neighborhood, optional: true
    belongs_to :image_upload, class_name: "Upload", optional: true
    has_many :upload_references, as: :target, dependent: :destroy

    validates :name, presence: true, length: { maximum: 200 }
    validates :contact_email, presence: true, length: { maximum: 500 }, email: true
    validates :instagram_handle, length: { maximum: 100 }, format: { with: /\A[a-zA-Z0-9._]*\z/ }
    validates :booking_url, length: { maximum: 2_000 }, url: true, allow_blank: true
    validates :shop_name, length: { maximum: 200 }
    validates :message, length: { maximum: 2_000 }

    before_validation :normalize_instagram_handle
    # Keeps the photo from being purged as unused while the request waits.
    after_save :reference_image, if: :saved_change_to_image_upload_id?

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

    # A shop named like an existing one (case ignored); anything else is left
    # for staff to read in the request.
    def matching_shop
      return if shop_name.blank?

      Shop.where("LOWER(name) = ?", shop_name.strip.downcase).first
    end

    def approve!
      transaction do
        entry =
          Entry.create!(
            name:,
            image_upload:,
            instagram_handle:,
            booking_url:,
            neighborhood:,
            active: false,
            specializations: specializations.to_a,
            genders: genders.to_a,
            shops: [matching_shop].compact,
          )
        destroy!
        entry
      end
    end

    private

    def reference_image
      UploadReference.ensure_exist!(upload_ids: [image_upload_id].compact, target: self)
    end

    def normalize_instagram_handle
      self.instagram_handle = instagram_handle.to_s.strip.delete_prefix("@")
    end
  end
end

# == Schema Information
#
# Table name: discourse_directory_join_requests
#
#  id                 :bigint           not null, primary key
#  booking_url        :string           default(""), not null
#  contact_email      :string           not null
#  gender_ids         :bigint           default([]), not null, is an Array
#  instagram_handle   :string           default(""), not null
#  ip_address         :inet
#  message            :text             default(""), not null
#  name               :string           not null
#  shop_name          :string           default(""), not null
#  specialization_ids :bigint           default([]), not null, is an Array
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  image_upload_id    :bigint
#  neighborhood_id    :bigint
#
# Indexes
#
#  index_discourse_directory_join_requests_on_created_at       (created_at)
#  index_discourse_directory_join_requests_on_image_upload_id  (image_upload_id)
#
# Foreign Keys
#
#  directory_join_requests_image_upload_fk  (image_upload_id => uploads.id) ON DELETE => nullify
#  directory_join_requests_neighborhood_fk  (neighborhood_id => discourse_directory_neighborhoods.id) ON DELETE => nullify
#
