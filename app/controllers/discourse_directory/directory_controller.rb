# frozen_string_literal: true

module DiscourseDirectory
  class DirectoryController < ::ApplicationController
    requires_plugin PLUGIN_NAME

    skip_before_action :preload_json,
                       :check_xhr,
                       :redirect_to_login_if_required,
                       :redirect_to_profile_if_required

    before_action :ensure_directory_enabled

    layout "no_ember"

    def index
      @kind = params[:kind] == "shops" ? "shops" : "people"
      @view = params[:view] == "map" ? "map" : "list"
      @query =
        DirectoryQuery.new(
          kind: @kind,
          specialization: params[:specialization],
          neighborhood: params[:neighborhood],
          district: params[:district],
          accessibility: params[:accessibility],
          query: params[:q],
          page: params[:page],
        )
      if @view == "map"
        @map_pins = MapPins.for(records: @query.map_records, kind: @kind)
      else
        @records = @query.records
      end
      @specializations = @query.specializations
      @neighborhoods = @query.neighborhoods.includes(:district)
      @districts = @query.districts
      @custom_body_class = "discourse-directory"
    end

    def person
      @kind = "people"
      @record =
        Entry
          .active
          .includes(
            :image_upload,
            :specializations,
            neighborhood: :district,
            shops: [:district, { neighborhood: :district }],
          )
          .find_by(id: params[:id])
      raise Discourse::NotFound if @record.blank?

      @map_pins = MapPins.for(records: [@record], kind: @kind)
      @custom_body_class = "discourse-directory discourse-directory--record"
      render :show
    end

    def shop
      @kind = "shops"
      @record =
        Shop
          .active
          .includes(:district, neighborhood: :district, entries: %i[neighborhood specializations])
          .find_by(id: params[:id])
      raise Discourse::NotFound if @record.blank?

      @map_pins = MapPins.for(records: [@record], kind: @kind)
      @custom_body_class = "discourse-directory discourse-directory--record"
      render :show
    end

    def removal
      @custom_body_class = "discourse-directory discourse-directory--removal"
    end

    def sitemap
      raise Discourse::NotFound if !SiteSetting.enable_sitemap

      @entries = Entry.active.includes(:image_upload).ordered
      @shops = Shop.active.ordered
      @last_modified_at = [
        Entry.active.maximum(:updated_at),
        Shop.active.maximum(:updated_at),
      ].compact.max
      expires_in 1.hour, public: true
      render layout: false, content_type: "text/xml; charset=UTF-8"
    end

    private

    def ensure_directory_enabled
      raise Discourse::NotFound if !SiteSetting.discourse_directory_enabled
    end
  end
end
