# frozen_string_literal: true

class CreateDiscourseDirectoryDistricts < ActiveRecord::Migration[8.0]
  def change
    create_table :discourse_directory_districts do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :prefix, null: false, default: ""
      t.integer :sort_order, null: false, default: 0
      t.timestamps
    end
    add_index :discourse_directory_districts, :slug, unique: true
    add_index :discourse_directory_districts,
              "LOWER(name)",
              unique: true,
              name: :directory_districts_lower_name
    add_index :discourse_directory_districts,
              "UPPER(prefix)",
              unique: true,
              where: "prefix <> ''",
              name: :directory_districts_upper_prefix

    %i[discourse_directory_neighborhoods discourse_directory_shops].each do |table|
      add_column table, :district_id, :bigint
      add_index table, :district_id
      add_foreign_key table,
                      :discourse_directory_districts,
                      column: :district_id,
                      on_delete: :nullify,
                      name: "#{table.to_s.delete_prefix("discourse_")}_district_fk"
    end
  end
end
