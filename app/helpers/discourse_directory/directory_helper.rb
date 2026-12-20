# frozen_string_literal: true

module DiscourseDirectory
  module DirectoryHelper
    def directory_root_path(query = {})
      path = "#{Discourse.base_path}/directory"
      query.present? ? "#{path}?#{query.to_query}" : path
    end

    def directory_record_path(record, kind)
      "#{Discourse.base_path}/directory/#{kind}/#{record.id}/#{record.slug}"
    end

    def directory_manage_path
      "#{Discourse.base_path}/directory/manage"
    end

    def directory_removal_path
      "#{Discourse.base_path}/directory/removal"
    end

    def directory_filter_params(overrides = {})
      {
        kind: @kind,
        view: @view,
        specialization: @query.specialization_slugs.presence,
        neighborhood: @query.neighborhood_slugs.presence,
        q: params[:q].presence,
      }.compact.merge(overrides).compact
    end

    # The summary line of a multi-select filter: "All neighborhoods", the one
    # picked, or how many.
    def directory_filter_summary(options, selected, all_key:, count_key:)
      picked = options.select { |option| selected.include?(option.slug) }
      return t(all_key) if picked.empty?
      return picked.first.name if picked.one?

      t(count_key, count: picked.size)
    end

    def directory_excerpt(record, length = 180)
      PrettyText.excerpt(record.bio_cooked.to_s, length)
    end

    def directory_person_initials(name)
      words = name.split
      words = [words.first, words.last] if words.size > 1
      words.map { |word| word.first.upcase }.join
    end

    def directory_geocoding_status(shop)
      status =
        if shop.geocoding_error.present?
          shop.geocoding_error == "not_found" ? "not_found" : "failed"
        elsif shop.located?
          "located"
        elsif shop.address.blank?
          "no_address"
        else
          "pending"
        end

      t("discourse_directory.geocoding.#{status}")
    end

    def directory_entry_label
      SiteSetting.discourse_directory_entry_singular
    end

    def directory_entries_label
      SiteSetting.discourse_directory_entry_plural
    end

    def directory_image_url(record)
      upload = record.display_image_upload
      return if upload.blank?

      GlobalPath.full_cdn_url(upload.url)
    end

    def directory_json_ld(record, kind)
      canonical_url = Discourse.base_url_no_prefix + directory_record_path(record, kind)
      data = {
        "@context" => "https://schema.org",
        "@type" => kind == "people" ? "Person" : "LocalBusiness",
        "@id" => "#{canonical_url}##{kind == "people" ? "person" : "business"}",
        "name" => record.name,
        "url" => canonical_url,
      }
      data["description"] = directory_excerpt(record, 300) if record.bio_cooked.present?
      data["image"] = directory_image_url(record) if directory_image_url(record).present?

      if kind == "people"
        add_person_json_ld(data, record)
      else
        add_shop_json_ld(data, record)
      end

      data
    end

    private

    def add_person_json_ld(data, record)
      if record.instagram_handle.present?
        data["sameAs"] = ["https://instagram.com/#{record.instagram_handle}"]
      end
      data["knowsAbout"] = record.specializations.map(&:name) if record.specializations.present?
      add_areas_served(data, record.all_neighborhoods)

      shops = record.shops.active.ordered
      if shops.present?
        data["worksFor"] = shops.map { |shop| directory_json_ld_reference(shop, "shops") }
      end

      return if record.booking_url.blank?

      data["potentialAction"] = { "@type" => "ReserveAction", "target" => record.booking_url }
    end

    def add_shop_json_ld(data, record)
      same_as = [record.website_url.presence]
      if record.instagram_handle.present?
        same_as << "https://instagram.com/#{record.instagram_handle}"
      end
      data["sameAs"] = same_as.compact.uniq if same_as.compact.present?

      if record.address.present? || record.neighborhood.present?
        data["address"] = {
          "@type" => "PostalAddress",
          "streetAddress" => record.address.presence,
          "addressLocality" => record.neighborhood&.name,
        }.compact
      end

      add_areas_served(data, [record.neighborhood].compact)
      entries = record.entries.active.ordered
      if entries.present?
        data["employee"] = entries.map { |entry| directory_json_ld_reference(entry, "people") }
        specializations = entries.flat_map(&:specializations).map(&:name).uniq.sort
        data["knowsAbout"] = specializations if specializations.present?
      end
    end

    def add_areas_served(data, neighborhoods)
      names = neighborhoods.map(&:name).uniq
      return if names.empty?

      data["areaServed"] = names.map { |name| { "@type" => "Place", "name" => name } }
    end

    def directory_json_ld_reference(record, kind)
      url = Discourse.base_url_no_prefix + directory_record_path(record, kind)
      {
        "@type" => kind == "people" ? "Person" : "LocalBusiness",
        "@id" => "#{url}##{kind == "people" ? "person" : "business"}",
        "name" => record.name,
        "url" => url,
      }
    end
  end
end
