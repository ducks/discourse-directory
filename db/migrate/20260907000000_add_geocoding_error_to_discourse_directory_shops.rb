# frozen_string_literal: true

class AddGeocodingErrorToDiscourseDirectoryShops < ActiveRecord::Migration[8.0]
  def change
    add_column :discourse_directory_shops, :geocoding_error, :string, null: false, default: ""
  end
end
