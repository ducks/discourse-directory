# frozen_string_literal: true

class AddImageToDiscourseDirectoryEntries < ActiveRecord::Migration[8.0]
  def change
    add_column :discourse_directory_entries, :image_upload_id, :bigint
    add_index :discourse_directory_entries, :image_upload_id
  end
end
