# frozen_string_literal: true

module Jobs
  module DiscourseDirectory
    class GeocodeShop < ::Jobs::Base
      def execute(args)
        return if !SiteSetting.discourse_directory_enabled

        shop = ::DiscourseDirectory::Shop.find_by(id: args[:shop_id])
        address = args[:address].to_s
        return if shop.nil? || address.blank? || shop.address != address

        coordinates =
          begin
            ::DiscourseDirectory::Geocoder.new.coordinates(address)
          rescue StandardError
            save_result(shop, address, geocoding_error: "failed")
            raise
          end

        if coordinates
          save_result(
            shop,
            address,
            latitude: coordinates.latitude,
            longitude: coordinates.longitude,
            geocoding_error: "",
          )
        else
          save_result(shop, address, geocoding_error: "not_found")
        end
      end

      private

      def save_result(shop, address, attributes)
        shop.with_lock do
          return if shop.address != address

          shop.update!(attributes)
        end
      end
    end
  end
end
