# frozen_string_literal: true

class AddShopListingToDiscourseDirectoryJoinRequests < ActiveRecord::Migration[8.0]
  def change
    change_table :discourse_directory_join_requests, bulk: true do |t|
      t.boolean :list_person, null: false, default: true
      t.boolean :list_shop, null: false, default: false
      t.string :shop_address, null: false, default: ""
      t.string :shop_website_url, null: false, default: ""
      t.string :shop_instagram_handle, null: false, default: ""
      t.boolean :shop_step_free_entrance
      t.boolean :shop_accessible_restroom
      t.boolean :shop_parking
      t.boolean :shop_transit_nearby
      t.text :shop_accessibility_notes, null: false, default: ""
      t.bigint :shop_image_upload_id
    end

    add_index :discourse_directory_join_requests, :shop_image_upload_id
    add_foreign_key :discourse_directory_join_requests,
                    :uploads,
                    column: :shop_image_upload_id,
                    on_delete: :nullify,
                    name: :directory_join_requests_shop_image_upload_fk
  end
end
