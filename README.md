# discourse-directory

A public directory for one local trade in one city. Each installation is the
scope: tattooers in Portland, plumbers in Chicago, or any other local trade.
Anonymous visitors can browse people and shops, search, filter by any number
of specializations and neighborhoods, and follow the many-to-many
relationships between people and the shops where they work. A record matches
any value picked within a filter and every filter in use.

Directory records are plugin-owned data, not Discourse users, topics, or tags.
That keeps public listings independent from forum membership and avoids leaking
directory taxonomy into the host site's global tag system.

## Installation

Add the plugin to your Discourse container configuration:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/ducks/discourse-directory.git
```

Rebuild the container, then enable `discourse_directory_enabled` in the admin
site settings. The plugin requires Discourse `3.5.0` or newer and follows the
current Discourse plugin API rather than maintaining separate release branches.

## Setup

1. Enable `discourse directory enabled` and set the directory title,
   description, and singular/plural labels for the listed trade.
   Set `discourse directory city` too; it fills the city in each shop's
   structured address.
2. Sign in as staff and visit `/directory/manage`.
3. Add districts if the city has them, then neighborhoods and specializations,
   then shops and people.
4. Visit `/directory` to see the anonymous public directory.

Staff see **Manage directory** in the header on directory pages. Administrators
also see **Admin**, linking to Discourse's full administration area. Anonymous
visitors retain the normal signup and login controls.

The plugin adds a Directory link to Discourse's community navigation. On cores
with the homepage API, select **Directory** in **default homepage** to serve the
directory directly at `/`. It is available to anonymous visitors and members;
normal forum routes such as `/latest` and `/categories` remain available.
Disabling the plugin restores the normal forum homepage. Login-required sites
retain Discourse's login screen at `/`, while `/directory` stays public.

On older cores, enable `discourse directory as homepage` for the legacy redirect
from `/` to `/directory`. After upgrading to a core with the homepage API, select
Directory in **default homepage**; the legacy switch no longer controls `/`.

When Discourse's sitemap setting is enabled, active people and shops are listed
at `/directory/sitemap.xml`. The plugin advertises that sitemap in the default
`robots.txt`, including on login-required sites where the forum topic sitemap
is intentionally omitted. Sites with a manually overridden `robots.txt` must
add the directory sitemap URL themselves.

A person may belong to several shops and have several specializations. Their
neighborhoods are derived from those shops. A direct neighborhood can also be
set for someone who works independently.

## Districts

Districts group neighborhoods into larger areas: Portland's quadrants, a city's
boroughs or wards. Rename them with `discourse directory district label` and its
plural, add them at `/directory/manage`, and group each neighborhood under one.
A shop is in its neighborhood's district.

Where addresses name the district, as Portland's do (1234 SE Division St), give
it an address prefix. A shop whose address contains a prefix as a word is placed
by the address instead, so a neighborhood that crosses a dividing line puts each
shop on the right side of it. Staff can also pick a shop's district on its form;
the pick stands until the address changes. Adding a prefix assigns existing
shops whose addresses name it.

In the public filter each district heads its neighborhoods with an "All of SE"
option, which matches shops in that district, the people at them, and people
whose direct neighborhood is grouped there. District and neighborhood picks combine within the one filter.
Cards and profiles read "Montavilla, SE".

### Importing places

A city's districts and neighborhoods can be loaded from a CSV instead of typed
in. The headers are `district,prefix,neighborhood`; a row may name only a
district, only a neighborhood, or both, and the prefix is optional:

```csv
district,prefix,neighborhood
SE,SE,Foster-Powell
SE,,Sellwood-Moreland
,,Riverside
```

From the Discourse directory, run a dry run, then apply:

```sh
bin/rake "directory:import_places[/path/to/places.csv]"
APPLY=1 bin/rake "directory:import_places[/path/to/places.csv]"
```

On a multisite install, choose the site with `RAILS_DB=<site>`. Names match
existing records with case ignored, districts are created in file order, and
nothing is deleted: neighborhoods missing from the file are listed so staff can
rename or remove them. An invalid row stops the import before anything is
written.

## Requests to be listed

Enable `discourse directory join requests enabled` to add an **Ask to be
listed** link to the directory footer. It opens a form at `/directory/join`
where someone asks to list themselves, their shop, or both. Everyone gives a
name, email and shop name. A person adds a photo, Instagram, booking link,
neighborhood, specializations and gender; a shop adds a photo, address,
website, Instagram and the accessibility answers. Details for a part not ticked
are discarded. Requests wait at the top of `/directory/manage`; nothing is
published until staff act.
Staff get a message in their inbox when requests arrive, at most once an hour.
It links the management page and leaves the requester's details out.

**Approve** creates inactive listings from the request and opens one for
editing: the person, working at the shop, or the shop alone. A shop whose name
matches one already in the directory is linked rather than created again, and
the submitted shop details are left out.
**Reject** discards it. Either way the request and its email are deleted. The
form allows three requests per connection an hour and stops taking new ones
while 200 are waiting.

## Pronouns

People can have pronouns, free text such as she/her or they/them, shown next to
their name on cards and their page. Staff set them on the person form, and
the join form asks for them as an optional field.

## Gender

Add the choices under **Gender** on `/directory/manage`, in the wording you
want. People pick their own on the join form, where it is optional, and
approving a request carries their choice over. A person can have several or
none. Visitors see it on the person page and can filter by it; it is left out
of cards and of the structured data search engines read. Only record what
someone chose for themselves.

## Accessibility

Shops can record whether they have a step-free entrance, an accessible
restroom, parking, and transit nearby. Each answer is yes, no, or not checked,
because an unchecked shop is not the same as one with stairs. Shop pages list
the answers staff have checked, plus free-text notes for anything the four miss,
and the structured data carries them as `amenityFeature`.

The Accessibility filter works differently from the others: every feature
picked must be a yes, since each one is a need rather than an alternative.
People match through any of their shops. The filter only offers features some
listed shop has.

## Maps

Shop addresses are geocoded after staff save them. The resulting coordinates
are stored with the shop, so public page views never call the geocoding service.
The daily geocoding job retries active shops that have an address but no
coordinates.

The directory has list and map views. The selected view stays in the URL when
searching, filtering, switching between people and shops, or clearing filters.
Map records and assets load only when opening the map view or a record page;
list requests only load the current page of results. The map places one marker per shop and
groups the matching people working there in its popup. Shop pages show their
location, while person pages show every located shop where that person works.

Staff can see each shop's map status on the management dashboard and shop edit
page. Failed lookups and unmatched addresses are recorded without applying stale
results after an address changes. Correcting an address clears the old status and
queues a new lookup; active shops without coordinates are also retried daily.

Maps use the bundled Leaflet library. The tile URL and attribution can be
changed with `discourse_directory_map_tile_url` and
`discourse_directory_map_attribution`; deployments are responsible for
following their chosen tile provider's usage policy.

## Instagram sync

People and shops with an Instagram handle are refreshed weekly when
`discourse_directory_instagram_sync_enabled` is enabled. A daily job queues the
profiles that are due, staggered to avoid sending a burst to Instagram. The sync caches the public profile name
and biography and downloads the current profile picture into Discourse's upload
store. A staff-uploaded photo, on a person or a shop, remains preferred over the
synchronized image.

Instagram does not provide this data through a supported anonymous API. The
sync is therefore best-effort: a missing field, throttled request, or changed
response is recorded on the directory record without deleting its last
successful metadata or image. Recent Instagram posts are not currently stored
as directory portfolio items.

Requests identify themselves as this Discourse server. Failures are sorted by
what they say about the next attempt:

- Instagram refusing the server (a login page, HTTP 401, 403 or 429) pauses
  all syncing for a day, doubling up to a week while refusals continue. Staff
  see the pause and its reason on `/directory/manage`.
- Any other failure (missing handle, a page without the profile) backs that
  profile off for 1, 2, 4 and up to 28 days. Changing the handle starts over.
- A success clears both.

"Sync now" on a profile ignores the pause and the backoff, so it doubles as a
check on whether Instagram has lifted a block. Pages without the embedded
profile JSON fall back to link-preview tags, which have the name and picture
but no biography; the last synced biography is kept.

The public directory deliberately remains available when Discourse's
`login_required` setting is enabled. Member accounts, an invite-only forum, and
self-service listing management are outside this plugin's scope.

## Operations and support

Directory records and relationships live in the Discourse database and are
included in normal Discourse backups. Uploaded and synchronized profile images
use Discourse's upload store and follow its configured local or object-storage
backup policy.

Before upgrading a production site, take a normal Discourse backup and test the
upgrade on a staging restore. Bugs and feature requests can be filed in this
repository's issue tracker. Instagram synchronization is explicitly
best-effort because it relies on Instagram's public page response; the public
directory and manually curated data do not depend on a successful sync.

## Development

Run the plugin specs and frontend lint from a Discourse checkout with this
repository mounted at `plugins/discourse-directory`:

```sh
LOAD_PLUGINS=1 bin/rspec plugins/discourse-directory/spec/
pnpm eslint --config eslint.config.mjs \
  plugins/discourse-directory/assets/javascripts \
  plugins/discourse-directory/public/javascripts \
  plugins/discourse-directory/test/javascripts
```

Pull requests and pushes to `main` run the reusable Discourse plugin CI
workflow against the current Discourse test environment.

For a local pre-release check, mount the plugin in a Discourse checkout and
run:

```sh
plugins/discourse-directory/script/release-check
```

The script prepares the test database, applies all plugin migrations, runs the
complete plugin spec suite, and lints its JavaScript. Set `DISCOURSE_ROOT` when
the plugin is not mounted beneath a checkout's `plugins` directory.

## License

This plugin is available under the [MIT License](LICENSE).
