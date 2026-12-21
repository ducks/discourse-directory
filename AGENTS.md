# discourse-directory agent guide

## What this plugin is

`discourse-directory` turns one Discourse installation into a public directory for one trade
in one city, such as tattooers in Portland or plumbers in Chicago. The deployment itself is
the scope; the plugin does not model cities or trades as top-level tenants.

Anonymous visitors can browse, search, and filter people and shops, follow the many-to-many
relationships between them, and open a public page for each record. Staff curate every record.
Listed people are not required to have Discourse accounts.

Member accounts, self-editing of listings, paid listings, and an invite-only member forum are
out of scope. People may ask to be listed (`JoinRequest`, below), but staff still create and
publish every record.

## Core design

Directory data belongs to the plugin. Do not represent people, shops, neighborhoods, or
specializations with Discourse users, topics, categories, or tags.

The main models are:

- `DiscourseDirectory::Entry`: a listed person. An entry can have one direct neighborhood,
  many shops, and many specializations.
- `DiscourseDirectory::Shop`: a shop with an optional neighborhood and district. A shop can have many
  entries.
- `DiscourseDirectory::Neighborhood`: curated filter taxonomy, optionally grouped under a district.
- `DiscourseDirectory::Specialization`: curated filter taxonomy for people.
- Pronouns are free text on `Entry` (and the join form), shown with the name on cards and person
  pages; not filtered, not in JSON-LD.
- `DiscourseDirectory::Gender`: curated filter taxonomy for people, self-reported on the join
  form. Shown on the person page and filterable, but kept out of cards and JSON-LD.
- `DiscourseDirectory::District`: a city's large division, such as a Portland quadrant, with
  the prefix addresses use for it (SE). The setting `discourse_directory_district_label` names
  them per city.
- `DiscourseDirectory::EntryShop`: join model between entries and shops.
- `DiscourseDirectory::EntrySpecialization`: join model between entries and specializations.
- `DiscourseDirectory::EntryGender`: join model between entries and genders.

An entry's visible neighborhoods are the union of its direct neighborhood and the
neighborhoods of its active shops. This supports independent workers and people working at
several shops.

A shop's district (`Shop#place_district`) is its own `district_id`, else its neighborhood's.
Most cities' addresses name no district, so the neighborhood is the usual source. Where they do,
a district has a prefix and the address wins, since neighborhoods can straddle district lines and
addresses cannot. `District.for_address` picks the first address word matching a prefix. Saving a
new address sets `district_id` when one matches and otherwise keeps it (staff can pick or clear it
on the form); a new or changed prefix claims matching shops. People with a direct neighborhood
are in its district.

Map locations belong to shops. Addresses are geocoded asynchronously and the resulting
coordinates are persisted; public requests must not call the geocoder. The public map groups
matching people under shop pins, and person pages inherit the locations of their active shops.
The main map must apply the same search and taxonomy filters as the grid.

The public pages are server-rendered ERB using Discourse's `no_ember` layout. The small Ember
surface is the initializer that adds the Directory link to the community sidebar. Styling
should use built-in Discourse CSS variables and components where practical.

`DirectoryQuery` owns public search, filters, pagination, and the relevant filter options. It
defaults unknown `kind` values to people and uses a page size of 24. Specialization, gender and neighborhood
filters take several slugs (`specialization[]`, `gender[]`, `neighborhood[]`; a single value from older links
still works): any slug within a filter matches, and all filters in use must match. `district[]`
belongs to the neighborhood filter: a district or neighborhood pick matches within it. The form
renders each as a `<details>` dropdown of checkboxes, so it needs no JavaScript.

Join requests (`/directory/join`, behind `discourse_directory_join_requests_enabled`) are a
queue, not listings, and nothing reads them publicly. One request lists a person (`list_person`),
a shop (`list_shop`, with `shop_*` columns mirroring `Shop`), or both; details of an unticked
part are discarded before validation. Approving creates an inactive `Shop` unless the shop name
matches an existing one (case ignored), then an inactive `Entry` linked to it; rejecting deletes.
Both delete the request, so emails are not kept. The public form
is rate limited per IP, capped at `JoinRequest::MAX_PENDING`, and has a honeypot field
(`company`) whose submissions get the normal thanks page and are dropped.
A new request queues `NotifyJoinRequest`, which sends the staff group a system message
(core `GroupMessage`, at most hourly) linking the manage page. It names no one, so requester
details never leave the plugin tables.

Shops answer a fixed list of accessibility features (`Shop::ACCESSIBILITY_FEATURES`) as
nullable booleans: NULL means not checked and must never be shown or filtered as "no".
`accessibility[]` takes feature names; unlike the other filters, a shop must have every one
picked, and people match through their active shops. Adding a feature takes a column, an
entry in that list, and a locale string.

## Public and staff behavior

Public routes are mounted below `/directory`:

- `/directory`: people/shops index, search, filters, and pagination.
- `/directory/people/:id/:slug`: person page.
- `/directory/shops/:id/:slug`: shop page.
- `/directory/removal`: listing-removal instructions.
- `/directory/sitemap.xml`: active records when Discourse sitemaps are enabled.

The numeric ID is authoritative; the slug is descriptive. Record pages emit canonical links,
meta descriptions, and schema.org JSON-LD (`Person` or `LocalBusiness`). Active records are
included in the directory sitemap, which is advertised through the default `robots.txt`.

Public directory controllers intentionally skip Discourse's login redirect. Anonymous access
must continue to work even when the host forum has `login_required` enabled.

Staff manage data at `/directory/manage`. The admin controller requires a logged-in staff user
and provides CRUD for people, shops, districts, neighborhoods, and specializations. Destructive actions
use confirmation pages. Bios are stored as raw and cooked text using `PrettyText`.

Uploaded and synchronized images use Discourse's `Upload` and `UploadReference` models. People and shops both
have a staff photo (`StaffImage`, `image_upload_id`) that takes precedence over the Instagram
image. A join request may carry the requester's photo, uploaded as the system user only after
the rest of the form validates and referenced by the request so it is not purged while waiting;
approving moves it to the entry, rejecting drops the reference. `ImageUpload.create` does the
image check and upload for every form. Preserve upload references whenever image behavior
changes so uploads are not incorrectly purged.

## Instagram synchronization

Instagram synchronization is best-effort and uses Instagram's public page response, not a
supported anonymous API. It may break or be throttled without warning.

When both the plugin and Instagram sync settings are enabled, a scheduled job runs daily and
queues a regular job for each person/shop whose handle is due (`InstagramProfileSyncer.due`):
not synced in the last week and not backing off. Jobs are staggered by ten seconds. A
successful sync stores the public profile name, biography, timestamp, and profile image in
Discourse's upload store. A failure records the error without deleting the last successful
metadata or image.

`InstagramClient` raises `Blocked` when Instagram refuses this server (login wall, 401/403/429),
`NotFound` for a missing or mismatched handle, and `Unreadable` when the page lacks the profile.
`Blocked` trips the site-wide `InstagramSyncPause` (PluginStore; one day, doubling to a week)
instead of counting against the record; other failures back the record off with
`instagram_sync_failures` and `instagram_sync_retry_at`. Staff "Sync now" passes `manual: true`
and ignores both. Requests send `Discourse.user_agent`; do not impersonate a crawler or browser.

Do not make the public directory depend on a successful Instagram request, and do not silently
expand the sync to scrape or store posts.

## Site settings

- `discourse_directory_enabled`: enables all plugin behavior.
- `discourse_directory_title`: public directory heading.
- `discourse_directory_description`: public summary/meta description.
- `discourse_directory_entry_singular`: singular label for a listed person/trade.
- `discourse_directory_entry_plural`: plural label.
- `discourse_directory_join_requests_enabled`: shows the public "Ask to be listed" form.
- `discourse_directory_show_navigation_link`: controls the community sidebar link.
- On cores with `register_homepage`, Directory is offered in the native `default_homepage`
  setting and rendered directly at `/`. Registration is anonymous and server-side.
- `discourse_directory_as_homepage`: legacy redirect on cores without the homepage API.
  When upgrading to a newer core, select Directory in `default_homepage` instead.
- `discourse_directory_instagram_sync_enabled`: controls scheduled and manual Instagram sync.
- `discourse_directory_map_tile_url`: Leaflet tile URL template.
- `discourse_directory_map_attribution`: attribution rendered on every map.

## Installation and use

Add the plugin to the Discourse container configuration:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/ducks/discourse-directory.git
```

Rebuild the container:

```sh
cd /var/discourse
./launcher rebuild app
```

Then enable `discourse_directory_enabled`, configure the labels and description, sign in as
staff, and populate `/directory/manage` in this order:

1. Districts (if the city has them), neighborhoods, and specializations.
   `directory:import_places` loads districts and neighborhoods from CSV (see the README);
   `PlaceImporter` owns it. It only adds and regroups, and applies a whole file or none of it.
2. Shops.
3. People and their shop/specialization relationships.

Directory tables are part of the normal Discourse database backup. Profile images follow the
host's configured upload-storage and backup policy.

## Development workflow

Always start short-lived feature or fix branches from `main`. Do not use worktrees or a
long-running integration branch. Merge completed branches back to `main` with merge commits.
Preserve unrelated user changes in a dirty working tree.

Prefer testing against a real Discourse checkout with DV. In this workspace the binary is
`~/discourse/dv/dv`. `dv import` targets the core Discourse repository and is not suitable when
the current checkout is a standalone plugin; use `dv plugin add` followed by `dv copy` for local
plugin changes.

Typical DV setup:

```sh
~/discourse/dv/dv start directory-dev
~/discourse/dv/dv plugin add https://github.com/ducks/discourse-directory.git \
  --name directory-dev
~/discourse/dv/dv copy "$PWD" directory-dev:/var/www/discourse/plugins/
```

Run the backend suite:

```sh
~/discourse/dv/dv run --name directory-dev -- \
  bin/rspec plugins/discourse-directory/spec
```

Run the repository release check from a mounted Discourse checkout:

```sh
plugins/discourse-directory/script/release-check
```

The release check prepares/migrates the test database, runs all plugin specs, and lints the
JavaScript. The standalone Ruby lint commands are:

```sh
bundle install
bundle exec rubocop .
bundle exec stree check Gemfile $(git ls-files '*.rb') \
  $(git ls-files '*.rake') $(git ls-files '*.thor')
```

The standard Discourse plugin workflow runs on pushes to `main` and pull requests. It checks
backend tests, frontend tests, linting, Zeitwerk loading/reloading, and schema annotations. The
separate screenshot workflow is manual-only.

## Invariants and common traps

- Do not manually `require` files below `app/`; Zeitwerk owns them. Manual loading can evaluate
  concerns twice and raise `ActiveSupport::Concern::MultipleIncludedBlocks` on a fresh boot.
- Keep the engine mount reload-safe. The application mount currently uses
  `Discourse::Application.routes.draw`; changing it to an accumulating route callback can add
  the same named mount twice during `Rails.application.reloader.reload!`.
- Test a Rails reload after changing routes or loading behavior:

  ```sh
  bin/rails runner 'Rails.application.reloader.reload!'
  ```

- Keep model schema annotations current. CI regenerates them and fails on any diff.
- Add a new migration for schema changes. Do not edit a migration that may already have run on
  an installed site.
- Public queries must return only active records. Staff management intentionally lists active
  and inactive records.
- Preserve anonymous access, canonical URLs, JSON-LD, sitemap behavior, and base-path support
  when changing public routes or views.
- Keep all user-facing text in the plugin locale files.
- Plugin rake files load twice (core's `Rake.add_rakelib` and the plugin's Rails engine), which
  gives a task two actions. Guard each task file with `Rake::Task.task_defined?`.
- Do not add demo people or shops to production migrations or default seeds. Development-only
  screenshot seed data belongs in `spec/screenshot_seed.rb`.
- Treat Instagram data as an optional cache. Hand-curated directory data must remain the source
  of truth.
