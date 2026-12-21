# frozen_string_literal: true

# name: discourse-directory
# about: A public directory for local tradespeople and shops
# version: 0.1.0
# authors: Jake Goldsborough
# url: https://github.com/ducks/discourse-directory
# required_version: 3.5.0

enabled_site_setting :discourse_directory_enabled

register_asset "stylesheets/discourse-directory.scss"

module ::DiscourseDirectory
  PLUGIN_NAME = "discourse-directory"
end

require_relative "lib/discourse_directory/engine"

after_initialize do
  require_relative "lib/discourse_directory/directory_query"
  require_relative "lib/discourse_directory/geocoder"
  require_relative "lib/discourse_directory/image_upload"
  require_relative "lib/discourse_directory/instagram_client"
  require_relative "lib/discourse_directory/instagram_profile_syncer"
  require_relative "lib/discourse_directory/instagram_sync_pause"
  require_relative "lib/discourse_directory/map_pins"
  require_relative "lib/discourse_directory/place_importer"

  UploadSecurity.register_custom_public_type("discourse_directory")
  public_reference_types = UploadSecurity::PUBLIC_UPLOAD_REFERENCE_TYPES
  if !public_reference_types.include?(DiscourseDirectory::Entry.name)
    public_reference_types << DiscourseDirectory::Entry.name
  end
  if !public_reference_types.include?(DiscourseDirectory::Shop.name)
    public_reference_types << DiscourseDirectory::Shop.name
  end

  if respond_to?(:register_homepage)
    register_homepage(
      "directory",
      name: "discourse_directory.homepage_option",
      path: "/directory",
      route: "discourse_directory/directory#index",
      anonymous: true,
      server_side: true,
    )
  else
    # Older cores use the legacy switch instead of the native homepage selector.
    Discourse::Application.routes.prepend do
      get "/",
          to: redirect("#{Discourse.base_path}/directory"),
          constraints: DiscourseDirectory::HomepageConstraint
    end
  end
end
