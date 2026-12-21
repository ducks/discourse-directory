# frozen_string_literal: true

class CreateDiscourseDirectoryGenders < ActiveRecord::Migration[8.0]
  def change
    create_table :discourse_directory_genders do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.timestamps
    end
    add_index :discourse_directory_genders, :slug, unique: true
    add_index :discourse_directory_genders,
              "LOWER(name)",
              unique: true,
              name: :directory_genders_lower_name

    create_table :discourse_directory_entry_genders do |t|
      t.bigint :entry_id, null: false
      t.bigint :gender_id, null: false
      t.timestamps
    end
    add_index :discourse_directory_entry_genders,
              %i[entry_id gender_id],
              unique: true,
              name: :directory_entry_genders_entry_gender
    add_index :discourse_directory_entry_genders,
              %i[gender_id entry_id],
              name: :directory_entry_genders_gender_entry
    add_foreign_key :discourse_directory_entry_genders,
                    :discourse_directory_entries,
                    column: :entry_id,
                    on_delete: :cascade,
                    name: :directory_entry_genders_entry_fk
    add_foreign_key :discourse_directory_entry_genders,
                    :discourse_directory_genders,
                    column: :gender_id,
                    on_delete: :cascade,
                    name: :directory_entry_genders_gender_fk

    add_column :discourse_directory_join_requests,
               :gender_ids,
               :bigint,
               array: true,
               null: false,
               default: []
  end
end
