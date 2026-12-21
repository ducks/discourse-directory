# frozen_string_literal: true

module DiscourseDirectory
  # A photo staff upload (or that came with a join request). It wins over the
  # Instagram picture, and shares its upload references so neither is purged.
  module StaffImage
    extend ActiveSupport::Concern

    included { belongs_to :image_upload, class_name: "Upload", optional: true }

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
  end
end
