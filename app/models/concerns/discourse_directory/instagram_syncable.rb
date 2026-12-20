# frozen_string_literal: true

module DiscourseDirectory
  module InstagramSyncable
    extend ActiveSupport::Concern

    included do
      belongs_to :instagram_image_upload, class_name: "Upload", optional: true
      has_many :upload_references, as: :target, dependent: :destroy

      validates :instagram_handle, length: { maximum: 100 }, format: { with: /\A[a-zA-Z0-9._]*\z/ }

      before_validation :normalize_instagram_handle
      before_update :reset_instagram_sync_backoff, if: :will_save_change_to_instagram_handle?
      after_save :update_directory_upload_references, if: :directory_upload_ids_changed?
    end

    def display_image_upload
      instagram_image_upload
    end

    private

    def directory_upload_ids
      [instagram_image_upload_id].compact
    end

    def directory_upload_ids_changed?
      saved_change_to_instagram_image_upload_id?
    end

    # A new handle is a new profile: drop the old one's failures and error.
    def reset_instagram_sync_backoff
      self.instagram_sync_failures = 0
      self.instagram_sync_retry_at = nil
      self.instagram_sync_error = ""
    end

    def normalize_instagram_handle
      self.instagram_handle = instagram_handle.to_s.strip.delete_prefix("@")
    end

    def update_directory_upload_references
      UploadReference.ensure_exist!(upload_ids: directory_upload_ids, target: self)
      upload_references.where.not(upload_id: directory_upload_ids).destroy_all
    end
  end
end
