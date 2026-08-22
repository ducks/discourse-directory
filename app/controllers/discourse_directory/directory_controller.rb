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
      @query =
        DirectoryQuery.new(
          kind: @kind,
          specialization: params[:specialization],
          neighborhood: params[:neighborhood],
          query: params[:q],
          page: params[:page]
        )
      @records = @query.records
      @specializations = @query.specializations
      @neighborhoods = @query.neighborhoods
      @custom_body_class = "discourse-directory"
    end

    def person
      @kind = "people"
      @record =
        Entry
          .active
          .includes(:image_upload, :neighborhood, :specializations, shops: :neighborhood)
          .find_by(id: params[:id])
      raise Discourse::NotFound if @record.blank?

      @custom_body_class = "discourse-directory discourse-directory--record"
      render :show
    end

    def shop
      @kind = "shops"
      @record =
        Shop
          .active
          .includes(:neighborhood, entries: %i[neighborhood specializations])
          .find_by(id: params[:id])
      raise Discourse::NotFound if @record.blank?

      @custom_body_class = "discourse-directory discourse-directory--record"
      render :show
    end

    private

    def ensure_directory_enabled
      raise Discourse::NotFound if !SiteSetting.discourse_directory_enabled
    end
  end
end
