# frozen_string_literal: true

class AddInstagramSyncToDiscourseDirectory < ActiveRecord::Migration[8.0]
  def change
    add_instagram_sync_columns(:discourse_directory_entries)
    add_column :discourse_directory_shops,
               :instagram_handle,
               :string,
               null: false,
               default: ""
    add_instagram_sync_columns(:discourse_directory_shops)
  end

  private

  def add_instagram_sync_columns(table)
    add_column table, :instagram_profile_name, :string, null: false, default: ""
    add_column table, :instagram_bio, :text, null: false, default: ""
    add_column table, :instagram_image_upload_id, :bigint
    add_column table, :instagram_synced_at, :datetime
    add_column table, :instagram_sync_error, :text, null: false, default: ""
    add_index table, :instagram_image_upload_id
  end
end
