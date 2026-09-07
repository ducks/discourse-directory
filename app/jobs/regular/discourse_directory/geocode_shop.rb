# frozen_string_literal: true

module Jobs
  module DiscourseDirectory
    class GeocodeShop < ::Jobs::Base
      def execute(args)
        return if !SiteSetting.discourse_directory_enabled

        shop = ::DiscourseDirectory::Shop.find_by(id: args[:shop_id])
        address = args[:address].to_s
        return if shop.nil? || address.blank? || shop.address != address

        coordinates = ::DiscourseDirectory::Geocoder.new.coordinates(address)
        return if coordinates.nil?

        shop.with_lock do
          return if shop.address != address

          shop.update!(latitude: coordinates.latitude, longitude: coordinates.longitude)
        end
      end
    end
  end
end
