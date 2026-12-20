# frozen_string_literal: true

module Jobs
  module DiscourseDirectory
    class SyncInstagramProfile < ::Jobs::Base
      def execute(args)
        return if !SiteSetting.discourse_directory_enabled
        return if !SiteSetting.discourse_directory_instagram_sync_enabled

        model =
          case args[:record_type]
          when ::DiscourseDirectory::Entry.name
            ::DiscourseDirectory::Entry
          when ::DiscourseDirectory::Shop.name
            ::DiscourseDirectory::Shop
          else
            return
          end
        record = model.find_by(id: args[:record_id])
        return if record.nil? || record.instagram_handle.blank?
        # Staff "Sync now" runs anyway, so it can show whether a pause is over.
        return if ::DiscourseDirectory::InstagramSyncPause.paused? && !args[:manual]

        ::DiscourseDirectory::InstagramProfileSyncer.sync(record)
      end
    end
  end
end
