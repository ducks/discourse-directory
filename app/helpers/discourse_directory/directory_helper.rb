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

    def directory_filter_params(overrides = {})
      {
        kind: @kind,
        specialization: params[:specialization].presence,
        neighborhood: params[:neighborhood].presence,
        q: params[:q].presence
      }.compact.merge(overrides).compact
    end

    def directory_excerpt(record, length = 180)
      PrettyText.excerpt(record.bio_cooked.to_s, length)
    end

    def directory_entry_label
      SiteSetting.discourse_directory_entry_singular
    end

    def directory_entries_label
      SiteSetting.discourse_directory_entry_plural
    end

    def directory_json_ld(record, kind)
      data = {
        "@context" => "https://schema.org",
        "@type" => kind == "people" ? "Person" : "LocalBusiness",
        "name" => record.name,
        "description" => directory_excerpt(record, 300),
        "url" => Discourse.base_url + directory_record_path(record, kind)
      }

      if kind == "people"
        data[
          "sameAs"
        ] = "https://instagram.com/#{record.instagram_handle}" if record.instagram_handle.present?
        if record.shops.active.present?
          data["worksFor"] = record.shops.active.map do |shop|
            {
              "@type" => "LocalBusiness",
              "name" => shop.name,
              "url" => Discourse.base_url + directory_record_path(shop, "shops")
            }
          end
        end
      elsif record.address.present?
        data["address"] = record.address
      end

      data
    end
  end
end
