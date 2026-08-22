# frozen_string_literal: true

module Jobs
  module DiscourseDirectory
    class SyncInstagramProfiles < ::Jobs::Scheduled
      every 1.day

      def execute(args = {})
        return if !SiteSetting.discourse_directory_enabled
        return if !SiteSetting.discourse_directory_instagram_sync_enabled

        records =
          [
            ::DiscourseDirectory::Entry,
            ::DiscourseDirectory::Shop
          ].flat_map { |model| model.where.not(instagram_handle: "").to_a }
        records.each_with_index do |record, index|
          Jobs.enqueue_in(
            index * 10.seconds,
            ::Jobs::DiscourseDirectory::SyncInstagramProfile,
            record_type: record.class.name,
            record_id: record.id
          )
        end
      end
    end
  end
end
