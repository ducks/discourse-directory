# frozen_string_literal: true

module Jobs
  module DiscourseDirectory
    # Tells staff a request to be listed is waiting. The message names no one,
    # so the requester's details stay in the plugin's queue, and it goes out at
    # most once an hour however many requests arrive.
    class NotifyJoinRequest < ::Jobs::Base
      def execute(_args)
        return if !SiteSetting.discourse_directory_enabled
        return if !::DiscourseDirectory::JoinRequest.exists?

        GroupMessage.create(
          Group[:staff].name,
          :discourse_directory_join_request,
          limit_once_per: 1.hour,
          message_params: {
            manage_url: "#{Discourse.base_url}/directory/manage",
          },
        )
      end
    end
  end
end
