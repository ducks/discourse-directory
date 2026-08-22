# frozen_string_literal: true

module DiscourseDirectory
  class InstagramProfileSyncer
    def self.sync(record, client: InstagramClient.new)
      new(record, client:).sync
    end

    def initialize(record, client:)
      @record = record
      @client = client
    end

    def sync
      profile = @client.profile(@record.instagram_handle)
      upload = @client.download_image(profile, @record.instagram_handle)
      @record.update!(
        instagram_profile_name: profile.name.to_s,
        instagram_bio: profile.bio.to_s,
        instagram_image_upload: upload,
        instagram_synced_at: Time.zone.now,
        instagram_sync_error: ""
      )
      true
    rescue => error
      @record.update_column(
        :instagram_sync_error,
        error.message.truncate(2_000)
      )
      Rails.logger.warn(
        "Discourse Directory Instagram sync failed for #{@record.class.name} " \
          "##{@record.id}: #{error.message}"
      )
      false
    end
  end
end
