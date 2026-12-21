# frozen_string_literal: true

module DiscourseDirectory
  class DirectoryQuery
    PAGE_SIZE = 24

    MAX_SELECTED = 50

    attr_reader :kind,
                :specialization_slugs,
                :gender_slugs,
                :neighborhood_slugs,
                :district_slugs,
                :accessibility_features,
                :query,
                :page,
                :total_count

    # Specializations and neighborhoods each take several slugs: a record
    # matches any of the slugs within a filter, and every filter in use.
    # Districts belong to the neighborhood filter: picking SE matches
    # anything in SE, alongside any neighborhoods picked.
    # Accessibility is the exception: each feature picked is a need, so a
    # shop must have every one of them.
    def initialize(
      kind:,
      specialization: nil,
      gender: nil,
      neighborhood: nil,
      district: nil,
      accessibility: nil,
      query: nil,
      page: 0
    )
      @kind = kind == "shops" ? "shops" : "people"
      @specialization_slugs = self.class.slugs(specialization)
      @gender_slugs = kind == "shops" ? [] : self.class.slugs(gender)
      @neighborhood_slugs = self.class.slugs(neighborhood)
      @district_slugs = self.class.slugs(district)
      @accessibility_features = self.class.slugs(accessibility) & Shop::ACCESSIBILITY_FEATURES
      @query = query.to_s.strip
      @page = [page.to_i, 0].max
      @total_count = 0
    end

    # A param arrives as one slug from older links, a list from the filter
    # checkboxes, or something else from a hand-edited URL.
    def self.slugs(value)
      list = value.is_a?(Array) ? value : [value]
      list.grep(String).map(&:strip).reject(&:blank?).uniq.first(MAX_SELECTED)
    end

    def filtered?
      query.present? || specialization_slugs.any? || gender_slugs.any? || place_filtered? ||
        accessibility_features.any?
    end

    def place_filtered?
      neighborhood_slugs.any? || district_slugs.any?
    end

    def records
      scope = filtered_scope.distinct
      @total_count = scope.count
      scope.ordered.offset(page * PAGE_SIZE).limit(PAGE_SIZE)
    end

    def map_records
      filtered_scope.distinct.ordered
    end

    def specializations
      return Specialization.none if kind == "shops"

      Specialization.where(
        id:
          EntrySpecialization.where(entry_id: Entry.active.select(:id)).select(:specialization_id),
      ).ordered
    end

    def genders
      return Gender.none if kind == "shops"

      Gender.where(
        id: EntryGender.where(entry_id: Entry.active.select(:id)).select(:gender_id),
      ).ordered
    end

    def neighborhoods
      ids =
        if kind == "shops"
          Shop.active.where.not(neighborhood_id: nil).select(:neighborhood_id)
        else
          direct_ids = Entry.active.where.not(neighborhood_id: nil).select(:neighborhood_id)
          shop_ids =
            Shop
              .active
              .where.not(neighborhood_id: nil)
              .where(id: EntryShop.where(entry_id: Entry.active.select(:id)).select(:shop_id))
              .select(:neighborhood_id)
          Neighborhood.where(id: direct_ids).or(Neighborhood.where(id: shop_ids)).select(:id)
        end

      Neighborhood.where(id: ids).ordered
    end

    # Districts with something to find: a listed neighborhood, or an active
    # shop (one with active people, on the people tab) placed there by its
    # address. Shops placed by neighborhood are covered by the first.
    def districts
      District
        .where(id: listed_shops.where.not(district_id: nil).select(:district_id))
        .or(
          District.where(
            id: neighborhoods.reorder(nil).where.not(district_id: nil).select(:district_id),
          ),
        )
        .ordered
    end

    # Features some listed shop has, so no option leads to an empty page.
    def accessibility_options
      shops = listed_shops
      Shop::ACCESSIBILITY_FEATURES.select { |feature| shops.where(feature => true).exists? }
    end

    def next_page?
      (page + 1) * PAGE_SIZE < total_count
    end

    def previous_page?
      page.positive?
    end

    private

    # Active shops, and on the people tab only those with someone listed.
    def listed_shops
      shops = Shop.active
      return shops if kind == "shops"

      shops.where(id: EntryShop.where(entry_id: Entry.active.select(:id)).select(:shop_id))
    end

    def accessible_shops
      Shop.active.where(accessibility_features.index_with(true))
    end

    def selected_neighborhood_ids
      Neighborhood.where(slug: neighborhood_slugs).pluck(:id)
    end

    def selected_district_ids
      District.where(slug: district_slugs).pluck(:id)
    end

    # A shop is in its own district, or failing that its neighborhood's
    # (Shop#place_district).
    def matching_place_shops(neighborhood_ids, district_ids)
      grouped = Neighborhood.where(district_id: district_ids).select(:id)
      Shop
        .active
        .where(neighborhood_id: neighborhood_ids)
        .or(Shop.active.where(district_id: district_ids))
        .or(Shop.active.where(district_id: nil, neighborhood_id: grouped))
    end

    def filtered_scope
      kind == "shops" ? filtered_shops : filtered_entries
    end

    def filtered_entries
      scope =
        Entry.active.includes(
          :image_upload,
          :specializations,
          :genders,
          neighborhood: :district,
          shops: [:district, { neighborhood: :district }],
        )

      if specialization_slugs.any?
        specialization_ids = Specialization.where(slug: specialization_slugs).pluck(:id)
        return scope.none if specialization_ids.empty?

        scope =
          scope.where(
            id: EntrySpecialization.where(specialization_id: specialization_ids).select(:entry_id),
          )
      end

      if gender_slugs.any?
        gender_ids = Gender.where(slug: gender_slugs).pluck(:id)
        return scope.none if gender_ids.empty?

        scope = scope.where(id: EntryGender.where(gender_id: gender_ids).select(:entry_id))
      end

      if place_filtered?
        neighborhood_ids = selected_neighborhood_ids
        district_ids = selected_district_ids
        return scope.none if neighborhood_ids.empty? && district_ids.empty?

        # Direct neighborhoods have no address, so a district reaches them
        # through the neighborhood's own district.
        direct_ids = neighborhood_ids + Neighborhood.where(district_id: district_ids).pluck(:id)
        shop_entry_ids =
          EntryShop.where(
            shop_id: matching_place_shops(neighborhood_ids, district_ids).select(:id),
          ).select(:entry_id)
        scope =
          scope.where(
            "discourse_directory_entries.neighborhood_id IN (:ids) OR discourse_directory_entries.id IN (:entry_ids)",
            ids: direct_ids,
            entry_ids: shop_entry_ids,
          )
      end

      if accessibility_features.any?
        scope =
          scope.where(id: EntryShop.where(shop_id: accessible_shops.select(:id)).select(:entry_id))
      end

      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.downcase)}%"
        matching_shop_entry_ids =
          EntryShop.where(
            shop_id: Shop.active.where("LOWER(name) LIKE ?", pattern).select(:id),
          ).select(:entry_id)
        scope =
          scope.where(
            "LOWER(discourse_directory_entries.name) LIKE :pattern OR LOWER(discourse_directory_entries.instagram_handle) LIKE :pattern OR discourse_directory_entries.id IN (:entry_ids)",
            pattern:,
            entry_ids: matching_shop_entry_ids,
          )
      end

      scope
    end

    def filtered_shops
      scope =
        Shop.active.includes(
          :district,
          :entries,
          :image_upload,
          :instagram_image_upload,
          neighborhood: :district,
        )

      if place_filtered?
        neighborhood_ids = selected_neighborhood_ids
        district_ids = selected_district_ids
        return scope.none if neighborhood_ids.empty? && district_ids.empty?

        scope = scope.where(id: matching_place_shops(neighborhood_ids, district_ids).select(:id))
      end

      scope = scope.where(id: accessible_shops.select(:id)) if accessibility_features.any?

      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.downcase)}%"
        scope = scope.where("LOWER(discourse_directory_shops.name) LIKE ?", pattern)
      end

      scope
    end
  end
end
