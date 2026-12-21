# frozen_string_literal: true

class CreateDiscourseDirectoryJoinRequests < ActiveRecord::Migration[8.0]
  def change
    create_table :discourse_directory_join_requests do |t|
      t.string :name, null: false
      t.string :contact_email, null: false
      t.string :instagram_handle, null: false, default: ""
      t.string :booking_url, null: false, default: ""
      t.string :shop_name, null: false, default: ""
      t.bigint :neighborhood_id
      t.bigint :specialization_ids, array: true, null: false, default: []
      t.text :message, null: false, default: ""
      t.inet :ip_address
      t.timestamps
    end

    add_index :discourse_directory_join_requests, :created_at
    add_foreign_key :discourse_directory_join_requests,
                    :discourse_directory_neighborhoods,
                    column: :neighborhood_id,
                    on_delete: :nullify,
                    name: "directory_join_requests_neighborhood_fk"
  end
end
