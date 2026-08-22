# frozen_string_literal: true

module DiscourseDirectory
  class DirectoryQuery
    PAGE_SIZE = 24

    attr_reader :kind,
                :specialization,
                :neighborhood,
                :query,
                :page,
                :total_count

    def initialize(
      kind:,
      specialization: nil,
      neighborhood: nil,
      query: nil,
      page: 0
    )
      @kind = kind == "shops" ? "shops" : "people"
      @specialization = specialization.to_s
      @neighborhood = neighborhood.to_s
      @query = query.to_s.strip
      @page = [page.to_i, 0].max
      @total_count = 0
    end

    def records
      scope = filtered_scope.distinct
      @total_count = scope.count
      scope.ordered.offset(page * PAGE_SIZE).limit(PAGE_SIZE)
    end

    def specializations
      return Specialization.none if kind == "shops"

      Specialization.where(
        id:
          EntrySpecialization.where(entry_id: Entry.active.select(:id)).select(
            :specialization_id
          )
      ).ordered
    end

    def neighborhoods
      ids =
        if kind == "shops"
          Shop.active.where.not(neighborhood_id: nil).select(:neighborhood_id)
        else
          direct_ids =
            Entry
              .active
              .where.not(neighborhood_id: nil)
              .select(:neighborhood_id)
          shop_ids =
            Shop
              .active
              .where.not(neighborhood_id: nil)
              .where(
                id:
                  EntryShop.where(entry_id: Entry.active.select(:id)).select(
                    :shop_id
                  )
              )
              .select(:neighborhood_id)
          Neighborhood
            .where(id: direct_ids)
            .or(Neighborhood.where(id: shop_ids))
            .select(:id)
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

    def filtered_scope
      kind == "shops" ? filtered_shops : filtered_entries
    end

    def filtered_entries
      scope =
        Entry.active.includes(
          :image_upload,
          :neighborhood,
          :specializations,
          shops: :neighborhood
        )

      if specialization.present?
        specialization_id = Specialization.find_by(slug: specialization)&.id
        return scope.none if specialization_id.blank?

        scope =
          scope.where(
            id: EntrySpecialization.where(specialization_id:).select(:entry_id)
          )
      end

      if neighborhood.present?
        neighborhood_id = Neighborhood.find_by(slug: neighborhood)&.id
        return scope.none if neighborhood_id.blank?

        shop_entry_ids =
          EntryShop.where(
            shop_id: Shop.active.where(neighborhood_id:).select(:id)
          ).select(:entry_id)
        scope =
          scope.where(
            "discourse_directory_entries.neighborhood_id = :id OR discourse_directory_entries.id IN (:entry_ids)",
            id: neighborhood_id,
            entry_ids: shop_entry_ids
          )
      end

      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.downcase)}%"
        matching_shop_entry_ids =
          EntryShop.where(
            shop_id:
              Shop.active.where("LOWER(name) LIKE ?", pattern).select(:id)
          ).select(:entry_id)
        scope =
          scope.where(
            "LOWER(discourse_directory_entries.name) LIKE :pattern OR LOWER(discourse_directory_entries.instagram_handle) LIKE :pattern OR discourse_directory_entries.id IN (:entry_ids)",
            pattern:,
            entry_ids: matching_shop_entry_ids
          )
      end

      scope
    end

    def filtered_shops
      scope = Shop.active.includes(:neighborhood, :entries)

      if neighborhood.present?
        neighborhood_id = Neighborhood.find_by(slug: neighborhood)&.id
        return scope.none if neighborhood_id.blank?

        scope = scope.where(neighborhood_id:)
      end

      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.downcase)}%"
        scope =
          scope.where("LOWER(discourse_directory_shops.name) LIKE ?", pattern)
      end

      scope
    end
  end
end
