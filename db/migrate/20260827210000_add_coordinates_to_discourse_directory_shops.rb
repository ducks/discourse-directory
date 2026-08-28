# frozen_string_literal: true

class AddCoordinatesToDiscourseDirectoryShops < ActiveRecord::Migration[8.0]
  def change
    add_column :discourse_directory_shops, :latitude, :decimal, precision: 10, scale: 7
    add_column :discourse_directory_shops, :longitude, :decimal, precision: 10, scale: 7
  end
end
