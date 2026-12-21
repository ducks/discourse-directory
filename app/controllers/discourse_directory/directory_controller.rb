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
          gender: params[:gender],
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
      @genders = @query.genders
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
            :genders,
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

    def join
      raise Discourse::NotFound if !SiteSetting.discourse_directory_join_requests_enabled

      @join_request = JoinRequest.new
      render_join_form
    end

    def create_join_request
      raise Discourse::NotFound if !SiteSetting.discourse_directory_join_requests_enabled

      # A hidden field people never see; bots fill it. They get the same
      # thanks page so they learn nothing.
      return render_join_sent if params[:company].present?

      limiter = RateLimiter.new(nil, "directory-join-#{request.remote_ip}", 3, 1.hour)
      @join_request = JoinRequest.new(join_request_attributes.merge(ip_address: request.remote_ip))

      if !limiter.can_perform?
        @join_request.errors.add(:base, I18n.t("discourse_directory.join.too_many"))
        return render_join_form(status: :too_many_requests)
      end

      if JoinRequest.queue_full?
        @join_request.errors.add(:base, I18n.t("discourse_directory.join.queue_full"))
        return render_join_form(status: :service_unavailable)
      end

      return render_join_form(status: :unprocessable_entity) if !@join_request.valid?

      # Uploaded only once the rest is valid, so a rejected form leaves no file,
      # and only for a part being listed.
      photos = { image_upload: :image, shop_image_upload: :shop_image }
      photos.delete(:image_upload) if !@join_request.list_person?
      photos.delete(:shop_image_upload) if !@join_request.list_shop?
      photos.each do |attribute, key|
        file = params.dig(:join_request, key)
        next if file.blank?

        upload = ImageUpload.create(file, record: @join_request, user_id: Discourse.system_user.id)
        return render_join_form(status: :unprocessable_entity) if upload.nil?

        @join_request.public_send("#{attribute}=", upload)
      end
      @join_request.save!

      limiter.performed!
      render_join_sent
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

    def render_join_form(status: :ok)
      @neighborhoods = Neighborhood.ordered
      @specializations = Specialization.ordered
      @genders = Gender.ordered
      @custom_body_class = "discourse-directory discourse-directory--join"
      render :join, status:
    end

    def render_join_sent
      @custom_body_class = "discourse-directory discourse-directory--join"
      render :join_sent
    end

    def join_request_attributes
      attributes =
        params.require(:join_request).permit(
          :list_person,
          :list_shop,
          :name,
          :contact_email,
          :pronouns,
          :instagram_handle,
          :booking_url,
          :shop_name,
          :neighborhood_id,
          :message,
          :shop_address,
          :shop_website_url,
          :shop_instagram_handle,
          :shop_accessibility_notes,
          *Shop::ACCESSIBILITY_FEATURES.map { |feature| :"shop_#{feature}" },
          specialization_ids: [],
          gender_ids: [],
        )
      attributes[:neighborhood_id] = Neighborhood.find_by(id: attributes[:neighborhood_id])&.id
      attributes[:specialization_ids] = Specialization.where(
        id: Array(attributes[:specialization_ids]),
      ).pluck(:id)
      attributes[:gender_ids] = Gender.where(id: Array(attributes[:gender_ids])).pluck(:id)
      attributes
    end

    def ensure_directory_enabled
      raise Discourse::NotFound if !SiteSetting.discourse_directory_enabled
    end
  end
end
