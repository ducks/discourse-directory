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
  require_relative "app/models/concerns/discourse_directory/instagram_syncable"
  require_relative "app/models/discourse_directory/neighborhood"
  require_relative "app/models/discourse_directory/specialization"
  require_relative "app/models/discourse_directory/entry"
  require_relative "app/models/discourse_directory/shop"
  require_relative "app/models/discourse_directory/entry_shop"
  require_relative "app/models/discourse_directory/entry_specialization"
  require_relative "lib/discourse_directory/directory_query"
  require_relative "lib/discourse_directory/instagram_client"
  require_relative "lib/discourse_directory/instagram_profile_syncer"

  UploadSecurity.register_custom_public_type("discourse_directory")
  public_reference_types = UploadSecurity::PUBLIC_UPLOAD_REFERENCE_TYPES
  if !public_reference_types.include?(DiscourseDirectory::Entry.name)
    public_reference_types << DiscourseDirectory::Entry.name
  end
  if !public_reference_types.include?(DiscourseDirectory::Shop.name)
    public_reference_types << DiscourseDirectory::Shop.name
  end

  Discourse::Application.routes.prepend do
    get "/",
        to: redirect("#{Discourse.base_path}/directory"),
        constraints: DiscourseDirectory::HomepageConstraint
  end
end
