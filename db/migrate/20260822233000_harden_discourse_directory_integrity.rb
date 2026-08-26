# frozen_string_literal: true

# Adds database-level relationship and taxonomy guarantees to directory data.
class HardenDiscourseDirectoryIntegrity < ActiveRecord::Migration[8.0]
  FOREIGN_KEYS = [
    %i[
      discourse_directory_entries
      discourse_directory_neighborhoods
      neighborhood_id
      nullify
      directory_entries_neighborhood_fk
    ],
    %i[
      discourse_directory_entries
      uploads
      image_upload_id
      nullify
      directory_entries_image_upload_fk
    ],
    %i[
      discourse_directory_entries
      uploads
      instagram_image_upload_id
      nullify
      directory_entries_instagram_upload_fk
    ],
    %i[
      discourse_directory_shops
      discourse_directory_neighborhoods
      neighborhood_id
      nullify
      directory_shops_neighborhood_fk
    ],
    %i[
      discourse_directory_shops
      uploads
      instagram_image_upload_id
      nullify
      directory_shops_instagram_upload_fk
    ],
    %i[
      discourse_directory_entry_shops
      discourse_directory_entries
      entry_id
      cascade
      directory_entry_shops_entry_fk
    ],
    %i[
      discourse_directory_entry_shops
      discourse_directory_shops
      shop_id
      cascade
      directory_entry_shops_shop_fk
    ],
    %i[
      discourse_directory_entry_specializations
      discourse_directory_entries
      entry_id
      cascade
      directory_entry_specializations_entry_fk
    ],
    %i[
      discourse_directory_entry_specializations
      discourse_directory_specializations
      specialization_id
      cascade
      directory_entry_specializations_specialization_fk
    ],
  ].freeze

  def up
    FOREIGN_KEYS.each do |from_table, to_table, column, on_delete, name|
      add_foreign_key from_table, to_table, column:, on_delete:, name:
    end

    add_taxonomy_name_indexes
  end

  def down
    remove_index :discourse_directory_specializations, name: :directory_specializations_lower_name
    remove_index :discourse_directory_neighborhoods, name: :directory_neighborhoods_lower_name

    FOREIGN_KEYS.reverse_each do |from_table, _to_table, _column, _on_delete, name|
      remove_foreign_key from_table, name:
    end
  end

  private

  def add_taxonomy_name_indexes
    add_index :discourse_directory_neighborhoods,
              "LOWER(name)",
              unique: true,
              name: :directory_neighborhoods_lower_name
    add_index :discourse_directory_specializations,
              "LOWER(name)",
              unique: true,
              name: :directory_specializations_lower_name
  end
end
