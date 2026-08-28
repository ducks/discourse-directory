# frozen_string_literal: true

module DiscourseDirectory
  class MapPins
    def self.for(records:, kind:)
      new(records:, kind:).pins
    end

    def initialize(records:, kind:)
      @records = records.to_a
      @kind = kind == "shops" ? "shops" : "people"
    end

    def pins
      kind == "shops" ? shop_pins : people_pins
    end

    private

    attr_reader :records, :kind

    def shop_pins
      records.filter_map do |shop|
        next if !shop.located?

        pin_for(shop, shop.entries.select(&:active?))
      end
    end

    def people_pins
      shops = {}
      records.each do |entry|
        entry.shops.each do |shop|
          next if !shop.active? || !shop.located?

          shops[shop.id] ||= { shop:, entries: [] }
          shops[shop.id][:entries] << entry
        end
      end

      shops.values.map { |item| pin_for(item[:shop], item[:entries]) }
    end

    def pin_for(shop, entries)
      {
        latitude: shop.latitude.to_f,
        longitude: shop.longitude.to_f,
        label: shop.name,
        url: record_path(shop, "shops"),
        address: shop.address,
        entries:
          entries.uniq.map { |entry| { label: entry.name, url: record_path(entry, "people") } },
      }
    end

    def record_path(record, record_kind)
      "#{Discourse.base_path}/directory/#{record_kind}/#{record.id}/#{record.slug}"
    end
  end
end
