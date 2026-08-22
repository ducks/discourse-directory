import getURL from "discourse/lib/get-url";
import { withPluginApi } from "discourse/lib/plugin-api";
import { i18n } from "discourse-i18n";

export default {
  name: "add-directory-to-sidebar",

  initialize(container) {
    const siteSettings = container.lookup("service:site-settings");
    if (
      !siteSettings.discourse_directory_enabled ||
      !siteSettings.discourse_directory_show_navigation_link
    ) {
      return;
    }

    withPluginApi((api) => {
      api.addCommunitySectionLink({
        name: "directory",
        href: getURL("/directory"),
        title: i18n("discourse_directory.navigation.title"),
        text: i18n("discourse_directory.navigation.title"),
        icon: "users",
      });
    });
  },
};
