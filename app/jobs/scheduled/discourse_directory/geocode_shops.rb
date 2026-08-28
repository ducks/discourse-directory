# frozen_string_literal: true

module Jobs
  module DiscourseDirectory
    class GeocodeShops < ::Jobs::Scheduled
      every 1.day

      def execute(args = {})
        return if !SiteSetting.discourse_directory_enabled

        shops =
          ::DiscourseDirectory::Shop
            .active
            .where.not(address: "")
            .where("latitude IS NULL OR longitude IS NULL")
        shops.find_each.with_index do |shop, index|
          Jobs.enqueue_in(
            index.seconds,
            ::Jobs::DiscourseDirectory::GeocodeShop,
            shop_id: shop.id,
            address: shop.address,
          )
        end
      end
    end
  end
end
