# discourse-directory

A public directory for one local trade in one city. Each installation is the
scope: tattooers in Portland, plumbers in Chicago, or any other local trade.
Anonymous visitors can browse people and shops, search, filter by
specialisation or neighborhood, and follow the many-to-many relationships
between people and the shops where they work.

Directory records are plugin-owned data, not Discourse users, topics, or tags.
That keeps public listings independent from forum membership and avoids leaking
directory taxonomy into the host site's global tag system.

## Setup

1. Enable `discourse directory enabled` and set the directory title,
   description, and singular/plural labels for the listed trade.
2. Sign in as staff and visit `/directory/manage`.
3. Add neighborhoods and specialisations, then create shops and people.
4. Visit `/directory` to see the anonymous public directory.

The plugin adds a Directory link to Discourse's community navigation. Enable
`discourse directory as homepage` to redirect `/` to `/directory`; normal forum
routes such as `/latest` and `/categories` remain available.

When Discourse's sitemap setting is enabled, active people and shops are listed
at `/directory/sitemap.xml`. The plugin advertises that sitemap in the default
`robots.txt`, including on login-required sites where the forum topic sitemap
is intentionally omitted. Sites with a manually overridden `robots.txt` must
add the directory sitemap URL themselves.

A person may belong to several shops and have several specialisations. Their
neighborhoods are derived from those shops. A direct neighborhood can also be
set for someone who works independently.

The public directory deliberately remains available when Discourse's
`login_required` setting is enabled. Member accounts, an invite-only forum, and
self-service listing management are outside this plugin's scope.
