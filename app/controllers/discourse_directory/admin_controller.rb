# frozen_string_literal: true

module DiscourseDirectory
  class AdminController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login
    helper DiscourseDirectory::DirectoryHelper

    skip_before_action :preload_json, :check_xhr
    before_action :ensure_staff

    layout "no_ember"

    def index
      load_dashboard
    end

    def new_entry
      @entry = Entry.new(active: true)
      load_entry_options
      render :entry_form
    end

    def create_entry
      @entry = Entry.new(entry_attributes)
      save_entry
    end

    def edit_entry
      @entry = Entry.find(params[:id])
      load_entry_options
      render :entry_form
    end

    def update_entry
      @entry = Entry.find(params[:id])
      @entry.assign_attributes(entry_attributes)
      save_entry
    end

    def delete_entry
      @record = Entry.find(params[:id])
      @kind = "people"
      render_delete_confirmation
    end

    def destroy_entry
      Entry.find(params[:id]).destroy!
      redirect_to manage_path, status: :see_other
    end

    def sync_entry_instagram
      enqueue_instagram_sync(Entry.find(params[:id]))
    end

    def new_shop
      @shop = Shop.new(active: true)
      load_shop_options
      render :shop_form
    end

    def create_shop
      @shop = Shop.new(shop_attributes)
      save_shop
    end

    def edit_shop
      @shop = Shop.find(params[:id])
      load_shop_options
      render :shop_form
    end

    def update_shop
      @shop = Shop.find(params[:id])
      @shop.assign_attributes(shop_attributes)
      save_shop
    end

    def delete_shop
      @record = Shop.find(params[:id])
      @kind = "shops"
      render_delete_confirmation
    end

    def destroy_shop
      Shop.find(params[:id]).destroy!
      redirect_to manage_path, status: :see_other
    end

    def sync_shop_instagram
      enqueue_instagram_sync(Shop.find(params[:id]))
    end

    def approve_join_request
      entry = JoinRequest.find(params[:id]).approve!
      redirect_to "#{manage_path}/people/#{entry.id}/edit", status: :see_other
    end

    def reject_join_request
      JoinRequest.find(params[:id]).destroy!
      redirect_to manage_path, status: :see_other
    end

    def create_district
      district =
        District.new(
          name: params.require(:name),
          prefix: params[:prefix].to_s,
          sort_order: params[:sort_order].to_i,
        )
      redirect_after_taxonomy_save(district)
    end

    def destroy_district
      destroy_taxonomy(District.find(params[:id]))
    end

    def create_neighborhood
      neighborhood =
        Neighborhood.new(name: params.require(:name), district_id: params[:district_id].presence)
      redirect_after_taxonomy_save(neighborhood)
    end

    def update_neighborhood
      neighborhood = Neighborhood.find(params[:id])
      neighborhood.district_id = params[:district_id].presence
      redirect_after_taxonomy_save(neighborhood)
    end

    def destroy_neighborhood
      destroy_taxonomy(Neighborhood.find(params[:id]))
    end

    def create_specialization
      specialization = Specialization.new(name: params.require(:name))
      redirect_after_taxonomy_save(specialization)
    end

    def destroy_specialization
      destroy_taxonomy(Specialization.find(params[:id]))
    end

    def create_gender
      redirect_after_taxonomy_save(Gender.new(name: params.require(:name)))
    end

    def destroy_gender
      destroy_taxonomy(Gender.find(params[:id]))
    end

    private

    def load_dashboard
      @join_requests = JoinRequest.includes(:neighborhood).oldest_first
      @entries = Entry.includes(:shops, :specializations, :genders).ordered
      @shops = Shop.includes(:district, :entries, neighborhood: :district).ordered
      @districts = District.ordered
      @neighborhoods = Neighborhood.includes(:district).ordered
      @specializations = Specialization.ordered
      @genders = Gender.ordered
      @custom_body_class = "discourse-directory discourse-directory--manage"
    end

    def load_entry_options
      @neighborhoods = Neighborhood.ordered
      @specializations = Specialization.ordered
      @genders = Gender.ordered
      @selected_gender_ids =
        params.key?(:gender_ids) ? selected_ids(:gender_ids, Gender) : @entry.gender_ids
      @shops = Shop.ordered
      @selected_specialization_ids =
        (
          if params.key?(:specialization_ids)
            selected_ids(:specialization_ids, Specialization)
          else
            @entry.specialization_ids
          end
        )
      @selected_shop_ids = params.key?(:shop_ids) ? selected_ids(:shop_ids, Shop) : @entry.shop_ids
      @custom_body_class = "discourse-directory discourse-directory--manage"
    end

    def load_shop_options
      @neighborhoods = Neighborhood.ordered
      @districts = District.ordered
      @custom_body_class = "discourse-directory discourse-directory--manage"
    end

    def render_delete_confirmation
      @custom_body_class = "discourse-directory discourse-directory--manage"
      render :delete_confirmation
    end

    def entry_attributes
      params
        .require(:entry)
        .permit(
          :name,
          :bio_raw,
          :instagram_handle,
          :booking_url,
          :neighborhood_id,
          :sort_order,
          :active,
        )
        .tap do |attributes|
          attributes[:neighborhood_id] = nil if attributes[:neighborhood_id].blank?
        end
    end

    def shop_attributes
      params
        .require(:shop)
        .permit(
          :name,
          :bio_raw,
          :address,
          :instagram_handle,
          :website_url,
          :neighborhood_id,
          :district_id,
          :accessibility_notes,
          *Shop::ACCESSIBILITY_FEATURES,
          :sort_order,
          :active,
        )
        .tap do |attributes|
          attributes[:neighborhood_id] = nil if attributes[:neighborhood_id].blank?
          attributes[:district_id] = nil if attributes[:district_id].blank?
        end
    end

    def save_entry
      Entry.transaction do
        assign_entry_image
        @entry.save!
        @entry.specialization_ids = selected_ids(:specialization_ids, Specialization)
        @entry.gender_ids = selected_ids(:gender_ids, Gender)
        @entry.shop_ids = selected_ids(:shop_ids, Shop)
      end
      redirect_to manage_path, status: :see_other
    rescue ActiveRecord::RecordInvalid
      load_entry_options
      render :entry_form, status: :unprocessable_entity
    end

    def assign_entry_image
      if params[:remove_image] == "1"
        @entry.image_upload = nil
        return
      end

      file = params.dig(:entry, :image)
      return if file.blank?

      if !FileHelper.is_supported_image?(file.original_filename)
        @entry.errors.add(:image_upload, I18n.t("discourse_directory.image_must_be_image"))
        raise ActiveRecord::RecordInvalid.new(@entry)
      end

      upload =
        UploadCreator.new(
          file.tempfile,
          file.original_filename,
          type: "discourse_directory",
        ).create_for(current_user.id)
      if upload.errors.present?
        upload.errors.full_messages.each { |message| @entry.errors.add(:image_upload, message) }
        raise ActiveRecord::RecordInvalid.new(@entry)
      end

      @entry.image_upload = upload
    end

    def save_shop
      @shop.save!
      redirect_to manage_path, status: :see_other
    rescue ActiveRecord::RecordInvalid
      load_shop_options
      render :shop_form, status: :unprocessable_entity
    end

    def selected_ids(key, model)
      ids = Array(params[key]).filter_map { |id| Integer(id, exception: false) }
      model.where(id: ids).pluck(:id)
    end

    def redirect_after_taxonomy_save(record)
      if record.save
        redirect_to manage_path, status: :see_other
      else
        redirect_to manage_path, alert: record.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy_taxonomy(record)
      if record.destroy
        redirect_to manage_path, status: :see_other
      else
        redirect_to manage_path, alert: record.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def enqueue_instagram_sync(record)
      if !SiteSetting.discourse_directory_instagram_sync_enabled
        redirect_to manage_path,
                    alert: I18n.t("discourse_directory.instagram_sync_disabled"),
                    status: :see_other
        return
      end

      if record.instagram_handle.blank?
        redirect_to manage_path,
                    alert: I18n.t("discourse_directory.instagram_not_configured"),
                    status: :see_other
        return
      end

      Jobs.enqueue(
        ::Jobs::DiscourseDirectory::SyncInstagramProfile,
        record_type: record.class.name,
        record_id: record.id,
        manual: true,
      )
      redirect_to manage_path,
                  notice: I18n.t("discourse_directory.instagram_sync_queued"),
                  status: :see_other
    end

    def manage_path
      "#{Discourse.base_path}/directory/manage"
    end
  end
end
