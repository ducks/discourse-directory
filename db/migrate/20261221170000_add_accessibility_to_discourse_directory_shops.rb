# frozen_string_literal: true

class AddAccessibilityToDiscourseDirectoryShops < ActiveRecord::Migration[8.0]
  def change
    # NULL means nobody has checked, which is not the same as "no".
    add_column :discourse_directory_shops, :step_free_entrance, :boolean
    add_column :discourse_directory_shops, :accessible_restroom, :boolean
    add_column :discourse_directory_shops, :parking, :boolean
    add_column :discourse_directory_shops, :transit_nearby, :boolean
    add_column :discourse_directory_shops, :accessibility_notes, :text, null: false, default: ""
  end
end
