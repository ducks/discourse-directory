# frozen_string_literal: true

module DiscourseDirectory
  # Syncs one record and decides when it is next due. A profile is synced at
  # most weekly; a failing one backs off (1, 2, 4 ... 28 days). A refusal from
  # Instagram is about this server rather than the profile, so it pauses all
  # syncing instead of counting against the record.
  class InstagramProfileSyncer
    INTERVAL = 7.days
    MAX_BACKOFF = 28.days

    def self.sync(record, client: InstagramClient.new)
      new(record, client:).sync
    end

    def self.due
      [Entry, Shop].flat_map do |model|
        model
          .where.not(instagram_handle: "")
          .where("instagram_synced_at IS NULL OR instagram_synced_at <= ?", INTERVAL.ago)
          .where("instagram_sync_retry_at IS NULL OR instagram_sync_retry_at <= ?", Time.zone.now)
          .order(:id)
          .to_a
      end
    end

    def self.backoff(failures)
      [1.day * (2**(failures - 1)), MAX_BACKOFF].min
    end

    def initialize(record, client:)
      @record = record
      @client = client
    end

    def sync
      profile = @client.profile(@record.instagram_handle)
      upload = @client.download_image(profile, @record.instagram_handle)
      attributes = {
        instagram_synced_at: Time.zone.now,
        instagram_sync_error: "",
        instagram_sync_failures: 0,
        instagram_sync_retry_at: nil,
      }
      # Nil means the page did not say; keep what the last sync found.
      attributes[:instagram_profile_name] = profile.name if !profile.name.nil?
      attributes[:instagram_bio] = profile.bio if !profile.bio.nil?
      attributes[:instagram_image_upload] = upload if upload
      @record.update!(attributes)
      InstagramSyncPause.clear!
      true
    rescue InstagramClient::Blocked => error
      InstagramSyncPause.trip!(error.message)
      record_error(error)
      false
    rescue => error
      failures = @record.instagram_sync_failures + 1
      @record.update_columns(
        instagram_sync_failures: failures,
        instagram_sync_retry_at: Time.zone.now + self.class.backoff(failures),
      )
      record_error(error)
      false
    end

    private

    def record_error(error)
      @record.update_column(:instagram_sync_error, error.message.truncate(2_000))
      Rails.logger.warn(
        "Discourse Directory Instagram sync failed for #{@record.class.name} " \
          "##{@record.id}: #{error.message}",
      )
    end
  end
end
