# frozen_string_literal: true

module DiscourseDirectory
  # Turns a submitted file into a Discourse upload, adding any problem to the
  # record's errors instead.
  module ImageUpload
    def self.create(file, record:, user_id:)
      if !FileHelper.is_supported_image?(file.original_filename)
        record.errors.add(:image_upload, I18n.t("discourse_directory.image_must_be_image"))
        return
      end

      upload =
        UploadCreator.new(
          file.tempfile,
          file.original_filename,
          type: "discourse_directory",
        ).create_for(user_id)
      if upload.errors.present?
        upload.errors.full_messages.each { |message| record.errors.add(:image_upload, message) }
        return
      end

      upload
    end
  end
end
