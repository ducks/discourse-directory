# frozen_string_literal: true

module DiscourseDirectory
  class HomepageConstraint
    def self.matches?(_request)
      SiteSetting.discourse_directory_enabled &&
        SiteSetting.discourse_directory_as_homepage
    end
  end

  class Engine < ::Rails::Engine
    engine_name PLUGIN_NAME
    isolate_namespace DiscourseDirectory
  end
end
