# frozen_string_literal: true

class AddInstagramSyncBackoffToDiscourseDirectory < ActiveRecord::Migration[8.0]
  def change
    %i[discourse_directory_entries discourse_directory_shops].each do |table|
      add_column table, :instagram_sync_failures, :integer, null: false, default: 0
      add_column table, :instagram_sync_retry_at, :datetime
    end
  end
end
