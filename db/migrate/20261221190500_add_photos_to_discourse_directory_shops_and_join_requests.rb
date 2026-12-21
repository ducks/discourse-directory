# frozen_string_literal: true

class AddPhotosToDiscourseDirectoryShopsAndJoinRequests < ActiveRecord::Migration[8.0]
  def change
    add_column :discourse_directory_shops, :image_upload_id, :bigint
    add_index :discourse_directory_shops, :image_upload_id
    add_foreign_key :discourse_directory_shops,
                    :uploads,
                    column: :image_upload_id,
                    on_delete: :nullify,
                    name: :directory_shops_image_upload_fk

    add_column :discourse_directory_join_requests, :image_upload_id, :bigint
    add_index :discourse_directory_join_requests, :image_upload_id
    add_foreign_key :discourse_directory_join_requests,
                    :uploads,
                    column: :image_upload_id,
                    on_delete: :nullify,
                    name: :directory_join_requests_image_upload_fk
  end
end
