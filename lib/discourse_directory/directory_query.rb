# frozen_string_literal: true

module DiscourseDirectory
  class DirectoryQuery
    PAGE_SIZE = 24

    MAX_SELECTED = 50

    attr_reader :kind, :specialization_slugs, :neighborhood_slugs, :query, :page, :total_count

    # Specializations and neighborhoods each take several slugs: a record
    # matches any of the slugs within a filter, and every filter in use.
    def initialize(kind:, specialization: nil, neighborhood: nil, query: nil, page: 0)
      @kind = kind == "shops" ? "shops" : "people"
      @specialization_slugs = self.class.slugs(specialization)
      @neighborhood_slugs = self.class.slugs(neighborhood)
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
      query.present? || specialization_slugs.any? || neighborhood_slugs.any?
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

    def next_page?
      (page + 1) * PAGE_SIZE < total_count
    end

    def previous_page?
      page.positive?
    end

    private

    def selected_neighborhood_ids
      Neighborhood.where(slug: neighborhood_slugs).pluck(:id)
    end

    def filtered_scope
      kind == "shops" ? filtered_shops : filtered_entries
    end

    def filtered_entries
      scope =
        Entry.active.includes(:image_upload, :neighborhood, :specializations, shops: :neighborhood)

      if specialization_slugs.any?
        specialization_ids = Specialization.where(slug: specialization_slugs).pluck(:id)
        return scope.none if specialization_ids.empty?

        scope =
          scope.where(
            id: EntrySpecialization.where(specialization_id: specialization_ids).select(:entry_id),
          )
      end

      if neighborhood_slugs.any?
        neighborhood_ids = selected_neighborhood_ids
        return scope.none if neighborhood_ids.empty?

        shop_entry_ids =
          EntryShop.where(
            shop_id: Shop.active.where(neighborhood_id: neighborhood_ids).select(:id),
          ).select(:entry_id)
        scope =
          scope.where(
            "discourse_directory_entries.neighborhood_id IN (:ids) OR discourse_directory_entries.id IN (:entry_ids)",
            ids: neighborhood_ids,
            entry_ids: shop_entry_ids,
          )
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
      scope = Shop.active.includes(:neighborhood, :entries)

      if neighborhood_slugs.any?
        neighborhood_ids = selected_neighborhood_ids
        return scope.none if neighborhood_ids.empty?

        scope = scope.where(neighborhood_id: neighborhood_ids)
      end

      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.downcase)}%"
        scope = scope.where("LOWER(discourse_directory_shops.name) LIKE ?", pattern)
      end

      scope
    end
  end
end
