import { click, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";
import { i18n } from "discourse-i18n";

acceptance("Directory sidebar navigation", function (needs) {
  needs.user();
  needs.settings({
    discourse_directory_enabled: true,
    discourse_directory_show_navigation_link: true,
    navigation_menu: "sidebar",
  });

  test("shows a link to the public directory", async function (assert) {
    await visit("/");
    await click(
      ".sidebar-section[data-section-name='community'] .sidebar-more-section-links-details-summary"
    );

    assert
      .dom(".sidebar-section-link[data-link-name='directory']")
      .hasText(i18n("discourse_directory.navigation.title"))
      .hasAttribute("href", "/directory");
  });
});
