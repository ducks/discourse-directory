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

    def directory_join_path
      "#{Discourse.base_path}/directory/join"
    end

    def directory_filter_params(overrides = {})
      {
        kind: @kind,
        view: @view,
        specialization: @query.specialization_slugs.presence,
        gender: @query.gender_slugs.presence,
        neighborhood: @query.neighborhood_slugs.presence,
        district: @query.district_slugs.presence,
        accessibility: @query.accessibility_features.presence,
        q: params[:q].presence,
      }.compact.merge(overrides).compact
    end

    # The summary line of a multi-select filter: "All neighborhoods", the one
    # picked, or how many.
    def directory_filter_summary(picked_names, all_key:, count_key:)
      return t(all_key) if picked_names.empty?
      return picked_names.first if picked_names.one?

      t(count_key, count: picked_names.size)
    end

    def directory_picked_names(options, selected)
      options.select { |option| selected.include?(option.slug) }.map(&:name)
    end

    DirectoryOption = Data.define(:slug, :name)

    def directory_accessibility_options(features)
      features.map do |feature|
        DirectoryOption.new(slug: feature, name: t("discourse_directory.accessibility.#{feature}"))
      end
    end

    # Only what was checked: a feature left unknown is not listed as missing.
    def directory_accessibility_facts(shop)
      DiscourseDirectory::Shop::ACCESSIBILITY_FEATURES.filter_map do |feature|
        next if shop[feature].nil?

        [t("discourse_directory.accessibility.#{feature}"), shop[feature]]
      end
    end

    # "Montavilla, NE": a shop's neighborhood and district. Either part may
    # be missing.
    def directory_shop_place(shop)
      [shop.neighborhood&.name, shop.place_district&.name].compact.join(", ").presence
    end

    # A person's places come from their active shops (so a Montavilla shop on
    # NE Glisan reads NE on both cards), then their direct neighborhood with
    # the district it is grouped under.
    def directory_person_places(entry)
      places = entry.shops.select(&:active?).filter_map { |shop| directory_shop_place(shop) }
      if entry.neighborhood
        places << [entry.neighborhood.name, entry.neighborhood.district&.name].compact.join(", ")
      end
      places.uniq
    end

    def directory_person_districts(entry)
      districts = entry.shops.select(&:active?).filter_map(&:place_district)
      districts << entry.neighborhood.district if entry.neighborhood&.district
      districts.uniq.sort_by { |district| [district.sort_order, district.name] }
    end

    def directory_district_label(plural: false)
      if plural
        SiteSetting.discourse_directory_district_label_plural
      else
        SiteSetting.discourse_directory_district_label
      end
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
          "addressLocality" =>
            SiteSetting.discourse_directory_city.presence || record.neighborhood&.name,
        }.compact
      end

      facts = directory_accessibility_facts(record)
      if facts.present?
        data["amenityFeature"] = facts.map do |name, value|
          { "@type" => "LocationFeatureSpecification", "name" => name, "value" => value }
        end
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
