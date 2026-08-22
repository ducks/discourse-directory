# frozen_string_literal: true

class CreateDiscourseDirectory < ActiveRecord::Migration[8.0]
  def change
    create_table :discourse_directory_neighborhoods do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.timestamps
    end
    add_index :discourse_directory_neighborhoods, :slug, unique: true

    create_table :discourse_directory_specializations do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.timestamps
    end
    add_index :discourse_directory_specializations, :slug, unique: true

    create_table :discourse_directory_entries do |t|
      t.string :name, null: false
      t.text :bio_raw, null: false, default: ""
      t.text :bio_cooked, null: false, default: ""
      t.string :instagram_handle, null: false, default: ""
      t.string :booking_url, null: false, default: ""
      t.bigint :neighborhood_id
      t.boolean :active, null: false, default: true
      t.integer :sort_order, null: false, default: 0
      t.timestamps
    end
    add_index :discourse_directory_entries, :neighborhood_id
    add_index :discourse_directory_entries, %i[active sort_order name]

    create_table :discourse_directory_shops do |t|
      t.string :name, null: false
      t.text :bio_raw, null: false, default: ""
      t.text :bio_cooked, null: false, default: ""
      t.string :address, null: false, default: ""
      t.string :website_url, null: false, default: ""
      t.bigint :neighborhood_id
      t.boolean :active, null: false, default: true
      t.integer :sort_order, null: false, default: 0
      t.timestamps
    end
    add_index :discourse_directory_shops, :neighborhood_id
    add_index :discourse_directory_shops, %i[active sort_order name]

    create_table :discourse_directory_entry_shops do |t|
      t.bigint :entry_id, null: false
      t.bigint :shop_id, null: false
      t.timestamps
    end
    add_index :discourse_directory_entry_shops,
              %i[entry_id shop_id],
              unique: true,
              name: :directory_entry_shops_entry_shop
    add_index :discourse_directory_entry_shops,
              %i[shop_id entry_id],
              name: :directory_entry_shops_shop_entry

    create_table :discourse_directory_entry_specializations do |t|
      t.bigint :entry_id, null: false
      t.bigint :specialization_id, null: false
      t.timestamps
    end
    add_index :discourse_directory_entry_specializations,
              %i[entry_id specialization_id],
              unique: true,
              name: :directory_entry_specializations_entry_specialization
    add_index :discourse_directory_entry_specializations,
              %i[specialization_id entry_id],
              name: :directory_entry_specializations_specialization_entry
  end
end
