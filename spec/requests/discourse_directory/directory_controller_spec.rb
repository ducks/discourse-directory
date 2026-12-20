# frozen_string_literal: true

RSpec.describe DiscourseDirectory::DirectoryController do
  fab!(:admin)
  fab!(:image_upload)

  let!(:mississippi) { DiscourseDirectory::Neighborhood.create!(name: "Mississippi") }
  let!(:sellwood) { DiscourseDirectory::Neighborhood.create!(name: "Sellwood") }
  let!(:fine_line) { DiscourseDirectory::Specialization.create!(name: "Fine line") }
  let!(:traditional) { DiscourseDirectory::Specialization.create!(name: "Traditional") }
  let!(:shop) do
    DiscourseDirectory::Shop.create!(
      name: "Rose City Tattoo",
      bio_raw: "A neighborhood tattoo shop.",
      address: "1234 N Example Avenue",
      instagram_handle: "rose.city.tattoo",
      website_url: "https://rosecity.example.com",
      instagram_image_upload: image_upload,
      neighborhood: mississippi,
      latitude: 45.5512,
      longitude: -122.6755,
    )
  end
  let!(:person) do
    DiscourseDirectory::Entry.create!(
      name: "River Stone",
      bio_raw: "Fine-line and botanical tattooing.",
      instagram_handle: "river.stone",
      booking_url: "https://booking.example.com/river-stone",
      image_upload:,
      shops: [shop],
      specializations: [fine_line],
    )
  end
  let!(:other_person) do
    DiscourseDirectory::Entry.create!(
      name: "Sam North",
      bio_raw: "Traditional tattooing.",
      neighborhood: sellwood,
      specializations: [traditional],
    )
  end

  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_title = "Portland Tattoo Directory"
  end

  it "is available anonymously when the rest of the site requires login" do
    SiteSetting.login_required = true

    get "/directory"

    expect(response.status).to eq(200)
    expect(response.body).to include("Portland Tattoo Directory")
    expect(response.body).to include(person.name)
    hero = Nokogiri.HTML5(response.body).at_css(".directory-hero")
    expect(hero.css("h1").map(&:text)).to eq([SiteSetting.discourse_directory_title])
    expect(hero.at_css(".directory-hero__eyebrow")).to be_nil
  end

  it "links to an anonymous listing correction and removal process" do
    SiteSetting.login_required = true
    SiteSetting.contact_email = "directory@example.com"

    get "/directory"

    expect(response.status).to eq(200)
    expect(response.body).to include("Request a correction or removal", "/directory/removal")

    get "/directory/removal"

    expect(response.status).to eq(200)
    expect(response.body).to include(
      "Request a listing correction or removal",
      "mailto:directory@example.com",
      "What happens next",
    )
  end

  it "falls back to the public About page without a contact email" do
    SiteSetting.contact_email = ""

    get "/directory/removal"

    expect(response.status).to eq(200)
    expect(response.body).to include("Use the contact information on", %(href="/about"))
    expect(response.body).not_to include("mailto:")
  end

  it "switches between people and shops" do
    get "/directory", params: { kind: "shops" }

    expect(response.status).to eq(200)
    grid = Nokogiri.HTML5(response.body).at_css(".directory-grid").text
    expect(grid).to include(shop.name)
    expect(grid).not_to include(person.name)
  end

  it "uses first and last initials for people without an image" do
    DiscourseDirectory::Entry.create!(name: "Mary Jane Watson")
    DiscourseDirectory::Entry.create!(name: "Kale")

    get "/directory"

    initials =
      Nokogiri
        .HTML5(response.body)
        .css(".directory-card")
        .to_h do |card|
          [
            card.at_css(".directory-card__title").text,
            card.at_css(".directory-card__placeholder")&.text&.strip,
          ]
        end
    expect(initials).to eq(
      "River Stone" => nil,
      "Sam North" => "SN",
      "Mary Jane Watson" => "MW",
      "Kale" => "K",
    )
  end

  it "shows direct and shop neighborhoods separately from specialization tags" do
    get "/directory"

    document = Nokogiri.HTML5(response.body)
    cards =
      document.css(".directory-card").index_by { |card| card.at_css(".directory-card__title").text }
    expect(cards[person.name].at_css(".directory-card__location").text).to eq("Mississippi")
    expect(cards[other_person.name].at_css(".directory-card__location").text).to eq("Sellwood")
    expect(cards[person.name].css(".directory-tags__item").map(&:text)).to eq(["Fine line"])
    expect(document.at_css(".directory-kind-nav [aria-current='page']")["href"]).to include(
      "kind=people",
    )

    get "/directory", params: { kind: "shops" }

    document = Nokogiri.HTML5(response.body)
    expect(document.at_css(".directory-card__location").text).to eq("Mississippi")
    expect(document.at_css(".directory-kind-nav [aria-current='page']")["href"]).to include(
      "kind=shops",
    )
  end

  it "filters people by specialization" do
    other_shop =
      DiscourseDirectory::Shop.create!(
        name: "Sellwood Tattoo",
        neighborhood: sellwood,
        latitude: 45.46,
        longitude: -122.65,
        entries: [other_person],
      )

    get "/directory", params: { specialization: fine_line.slug, view: "map" }

    expect(response.body).to include(person.name)
    expect(response.body).not_to include(other_person.name)
    expect(map_pins.flat_map { |pin| pin.fetch("entries") }.pluck("label")).to contain_exactly(
      person.name,
    )
    expect(map_pins.pluck("label")).not_to include(other_shop.name)

    get "/directory", params: { neighborhood: sellwood.slug, view: "map" }
    expect(map_pins.pluck("label")).to contain_exactly(other_shop.name)

    get "/directory", params: { kind: "shops", q: "Rose City", view: "map" }
    expect(map_pins.pluck("label")).to contain_exactly(shop.name)
  end

  it "keeps list requests paginated without building map data" do
    25.times { |index| DiscourseDirectory::Entry.create!(name: "Person #{index}", shops: [shop]) }
    DiscourseDirectory::DirectoryQuery.any_instance.expects(:map_records).never

    get "/directory"

    document = Nokogiri.HTML5(response.body)
    expect(document.css(".directory-grid > *").size).to eq(24)
    expect(document.at_css("[data-directory-view='map']")["href"]).to include("view=map")
    expect(document.at_css(".directory-map__data")).to be_nil
    expect(response.body).not_to include("leaflet.js", "directory-map.js")

    get document.at_css(".directory-pagination a")["href"]
    expect(Nokogiri.HTML5(response.body).css(".directory-grid > *").size).to eq(3)
  end

  it "includes matches beyond the first page on maps and excludes inactive records" do
    25.times { |index| DiscourseDirectory::Entry.create!(name: "Person #{index}", shops: [shop]) }
    DiscourseDirectory::Entry.create!(name: "Hidden person", shops: [shop], active: false)
    DiscourseDirectory::Shop.create!(
      name: "Hidden shop",
      entries: [person],
      latitude: 45.5,
      longitude: -122.6,
      active: false,
    )

    get "/directory", params: { view: "map", page: 99 }

    expect(map_pins.size).to eq(1)
    expect(map_pins.first.fetch("entries").size).to eq(26)
    expect(map_pins.first.fetch("entries").pluck("label")).not_to include("Hidden person")
    expect(Nokogiri.HTML5(response.body).at_css(".directory-pagination")).to be_nil
  end

  it "preserves map view and filters in navigation and search forms" do
    SiteSetting.login_required = true
    get "/directory",
        params: {
          view: "map",
          q: "River",
          specialization: fine_line.slug,
          neighborhood: mississippi.slug,
        }

    expect(response.status).to eq(200)
    document = Nokogiri.HTML5(response.body)
    expect(document.at_css("input[name='view']")["value"]).to eq("map")
    expect(document.at_css("[data-directory-view='map']")["aria-current"]).to eq("page")
    shops_url = document.css(".directory-kind-nav a").last["href"]
    expect(Rack::Utils.parse_query(URI(shops_url).query)).to eq(
      "kind" => "shops",
      "view" => "map",
      "q" => "River",
      "neighborhood[]" => mississippi.slug,
    )
    clear_url = document.at_css(".directory-filters__actions a")["href"]
    expect(Rack::Utils.parse_query(URI(clear_url).query)).to eq("kind" => "people", "view" => "map")

    get document.at_css("[data-directory-view='list']")["href"]
    expect(Nokogiri.HTML5(response.body).css(".directory-grid > *").size).to eq(1)
    expect(response.body).to include(person.name)
  end

  it "keeps map mode for empty results and lets visitors switch back to the list" do
    get "/directory", params: { view: "map", neighborhood: sellwood.slug }

    document = Nokogiri.HTML5(response.body)
    expect(document.at_css(".directory-empty").text).to include("No mapped locations")
    expect(document.at_css("input[name='view']")["value"]).to eq("map")
    expect(document.at_css(".directory-map__data")).to be_nil
    get document.at_css("[data-directory-view='list']")["href"]
    expect(response.body).to include(other_person.name)
  end

  it "defaults unknown views to the list" do
    get "/directory", params: { view: "unknown" }

    document = Nokogiri.HTML5(response.body)
    expect(document.at_css("[data-directory-view='list']")["aria-current"]).to eq("page")
    expect(document.at_css(".directory-grid")).to be_present
  end

  it "includes the forum base path in map navigation and pin URLs" do
    Discourse.stubs(:base_path).returns("/community")

    get "/directory", params: { view: "map" }

    document = Nokogiri.HTML5(response.body)
    expect(document.at_css(".directory-filters")["action"]).to eq("/community/directory")
    expect(document.at_css("[data-directory-view='list']")["href"]).to start_with(
      "/community/directory?",
    )
    expect(map_pins.first.fetch("url")).to start_with("/community/directory/shops/")
    expect(map_pins.first.fetch("entries").first.fetch("url")).to start_with(
      "/community/directory/people/",
    )
  end

  it "filters people by either their shop or direct neighborhood" do
    get "/directory", params: { neighborhood: mississippi.slug }
    expect(response.body).to include(person.name)
    expect(response.body).not_to include(other_person.name)

    get "/directory", params: { neighborhood: sellwood.slug }
    expect(response.body).to include(other_person.name)
    expect(response.body).not_to include(person.name)
  end

  it "matches any picked value within a filter and every filter in use" do
    third =
      DiscourseDirectory::Entry.create!(
        name: "Jo Vale",
        neighborhood: sellwood,
        specializations: [fine_line],
      )

    get "/directory", params: { specialization: [fine_line.slug, traditional.slug] }
    expect(response.body).to include(person.name, other_person.name, third.name)

    get "/directory", params: { neighborhood: [mississippi.slug, sellwood.slug] }
    expect(response.body).to include(person.name, other_person.name, third.name)

    get "/directory", params: { specialization: [fine_line.slug], neighborhood: [sellwood.slug] }
    expect(response.body).to include(third.name)
    expect(response.body).not_to include(person.name, other_person.name)

    get "/directory",
        params: {
          specialization: [fine_line.slug, traditional.slug],
          neighborhood: [sellwood.slug],
        }
    expect(response.body).to include(other_person.name, third.name)
    expect(response.body).not_to include(person.name)
  end

  it "checks the picked boxes and summarizes them" do
    get "/directory", params: { specialization: [fine_line.slug, traditional.slug] }

    document = Nokogiri.HTML5(response.body)
    checked = document.css("input[name='specialization[]'][checked]").map { |input| input["value"] }
    expect(checked).to contain_exactly(fine_line.slug, traditional.slug)
    summaries =
      document.css(".directory-multi-filter__summary").map { |summary| summary.text.strip }
    expect(summaries).to eq(["2 specializations", "All neighborhoods"])

    get "/directory", params: { neighborhood: [sellwood.slug] }
    summaries =
      Nokogiri
        .HTML5(response.body)
        .css(".directory-multi-filter__summary")
        .map { |summary| summary.text.strip }
    expect(summaries).to eq(["All specializations", "Sellwood"])
  end

  it "still reads single-value filter links and ignores malformed ones" do
    get "/directory", params: { specialization: traditional.slug }
    expect(response.body).to include(other_person.name)
    expect(response.body).not_to include(person.name)

    get "/directory?specialization[evil]=1"
    expect(response.status).to eq(200)
    expect(response.body).to include(person.name, other_person.name)
  end

  it "uses the known slugs when some are unknown, and shows none when all are" do
    get "/directory", params: { specialization: [traditional.slug, "nope"] }
    expect(response.body).to include(other_person.name)
    expect(response.body).not_to include(person.name)

    get "/directory", params: { specialization: ["nope"] }
    expect(response.body).not_to include(person.name, other_person.name)
  end

  it "finds a person by the name of their shop" do
    get "/directory", params: { q: "Rose City" }

    expect(response.body).to include(person.name)
    expect(response.body).not_to include(other_person.name)
  end

  it "renders public person and shop pages with their relationships" do
    get "/directory/people/#{person.id}/#{person.slug}"

    expect(response.status).to eq(200)
    expect(response.body).to include("Fine-line and botanical tattooing.")
    expect(response.body).to include(shop.name)
    expect(response.body).to include(%(class="directory-record__image"))
    expect(response.body).to include(image_upload.url)
    expect(map_pins).to contain_exactly(
      include(
        "label" => shop.name,
        "latitude" => shop.latitude.to_f,
        "longitude" => shop.longitude.to_f,
      ),
    )
    person_data = json_ld
    expect(person_data).to include(
      "@context" => "https://schema.org",
      "@type" => "Person",
      "@id" => "#{Discourse.base_url}/directory/people/#{person.id}/#{person.slug}#person",
      "name" => person.name,
      "knowsAbout" => [fine_line.name],
      "sameAs" => ["https://instagram.com/river.stone"],
      "image" => GlobalPath.full_cdn_url(image_upload.url),
    )
    expect(person_data.fetch("areaServed")).to eq(
      [{ "@type" => "Place", "name" => mississippi.name }],
    )
    expect(person_data.fetch("worksFor").first).to include(
      "@type" => "LocalBusiness",
      "@id" => "#{Discourse.base_url}/directory/shops/#{shop.id}/#{shop.slug}#business",
      "name" => shop.name,
    )
    expect(person_data.dig("potentialAction", "target")).to eq(person.booking_url)

    get "/directory/shops/#{shop.id}/#{shop.slug}"

    expect(response.status).to eq(200)
    expect(response.body).to include(person.name)
    expect(response.body).to include(%(class="directory-record__image"))
    expect(response.body).to include("instagram.com/rose.city.tattoo")
    expect(map_pins).to contain_exactly(
      include("label" => shop.name, "entries" => [include("label" => person.name)]),
    )
    shop_data = json_ld
    expect(shop_data).to include(
      "@context" => "https://schema.org",
      "@type" => "LocalBusiness",
      "@id" => "#{Discourse.base_url}/directory/shops/#{shop.id}/#{shop.slug}#business",
      "name" => shop.name,
      "sameAs" => [shop.website_url, "https://instagram.com/#{shop.instagram_handle}"],
      "image" => GlobalPath.full_cdn_url(image_upload.url),
      "knowsAbout" => [fine_line.name],
    )
    expect(shop_data.fetch("address")).to eq(
      "@type" => "PostalAddress",
      "streetAddress" => shop.address,
      "addressLocality" => mississippi.name,
    )
    expect(shop_data.fetch("employee").first).to include(
      "@type" => "Person",
      "@id" => "#{Discourse.base_url}/directory/people/#{person.id}/#{person.slug}#person",
      "name" => person.name,
    )
  end

  it "does not expose inactive records" do
    person.update!(active: false)
    shop.update!(active: false)

    get "/directory"
    expect(response.body).not_to include(person.name)

    get "/directory/people/#{person.id}/#{person.slug}"
    expect(response.status).to eq(404)
  end

  it "does not expose inactive relationships in structured data" do
    inactive_shop =
      DiscourseDirectory::Shop.create!(name: "Closed Shop", active: false, entries: [person])
    inactive_person =
      DiscourseDirectory::Entry.create!(name: "Former Artist", active: false, shops: [shop])

    get "/directory/people/#{person.id}/#{person.slug}"
    expect(json_ld.fetch("worksFor").map { |business| business["name"] }).not_to include(
      inactive_shop.name,
    )

    get "/directory/shops/#{shop.id}/#{shop.slug}"
    expect(json_ld.fetch("employee").map { |employee| employee["name"] }).not_to include(
      inactive_person.name,
    )
  end

  it "publishes active directory records in its sitemap" do
    SiteSetting.enable_sitemap = true
    inactive_person = DiscourseDirectory::Entry.create!(name: "Hidden Person", active: false)

    get "/directory/sitemap.xml"

    expect(response.status).to eq(200)
    expect(response.media_type).to eq("text/xml")
    document = Nokogiri.XML(response.body)
    locations = document.xpath("//*[local-name()='loc']").map(&:text)
    expect(locations).to include(
      "#{Discourse.base_url}/directory",
      "#{Discourse.base_url}/directory/people/#{person.id}/#{person.slug}",
      "#{Discourse.base_url}/directory/shops/#{shop.id}/#{shop.slug}",
      GlobalPath.full_cdn_url(image_upload.url),
    )
    expect(response.body).not_to include(inactive_person.slug)
  end

  it "advertises the directory sitemap when the forum requires login" do
    SiteSetting.enable_sitemap = true
    SiteSetting.login_required = true
    SiteSetting.allow_index_in_robots_txt = true

    get "/robots.txt"

    expect(response.body).to include("Sitemap: #{Discourse.base_url}/directory/sitemap.xml")
  end

  if Plugin::Instance.method_defined?(:register_homepage)
    describe "native homepage" do
      before do
        SiteSetting.has_login_hint = false
        SiteSetting.default_homepage = "directory"
      end

      it "offers the directory in the homepage selector" do
        expect(HomepageSiteSetting.choices).to include("directory")
        expect(SiteSetting.anonymous_homepage).to eq("directory")
      end

      it "serves the directory at the root without redirecting anonymous visitors" do
        get "/"

        expect(response.status).to eq(200)
        expect(response.headers["Location"]).to be_nil
        expect(response.body).to include(person.name, "/directory/people/#{person.id}")
        expect(Nokogiri.HTML5(response.body).at_css(".directory-grid")).to be_present
      end

      it "serves the directory to signed-in members" do
        sign_in(Fabricate(:user))

        get "/"

        expect(response.status).to eq(200)
        expect(Nokogiri.HTML5(response.body).at_css(".directory-grid")).to be_present
      end

      it "does not let the legacy switch override a different native homepage" do
        SiteSetting.default_homepage = "latest"
        SiteSetting.discourse_directory_as_homepage = true

        get "/"

        expect(response.status).to eq(200)
        expect(Nokogiri.HTML5(response.body).at_css(".directory-grid")).to be_nil
      end

      it "falls back to the forum when the directory is disabled" do
        SiteSetting.discourse_directory_enabled = false

        expect(HomepageSiteSetting.choices).not_to include("directory")
        get "/"

        expect(response.status).to eq(200)
        expect(Nokogiri.HTML5(response.body).at_css(".directory-grid")).to be_nil
      end

      it "respects login-required at the homepage while keeping the explicit directory public" do
        SiteSetting.login_required = true

        get "/"
        expect(Nokogiri.HTML5(response.body).at_css(".directory-grid")).to be_nil

        get "/directory"
        expect(response.status).to eq(200)
        expect(Nokogiri.HTML5(response.body).at_css(".directory-grid")).to be_present
      end

      it "keeps the normal forum route available" do
        get "/latest"

        expect(response.status).to eq(200)
        expect(Nokogiri.HTML5(response.body).at_css(".directory-grid")).to be_nil
      end
    end
  else
    it "can redirect the site homepage to the directory on older cores" do
      SiteSetting.discourse_directory_as_homepage = true

      get "/"

      expect(response).to redirect_to("/directory")
    end
  end

  it "places linked workplaces beneath the person's name and labels the Instagram handle" do
    get "/directory/people/#{person.id}/#{person.slug}"

    document = Nokogiri.HTML5(response.body)
    workplaces = document.at_css(".directory-record__title + .directory-record__workplaces")
    expect(workplaces.at_css("a")["href"]).to eq("/directory/shops/#{shop.id}/#{shop.slug}")
    expect(workplaces.text).to include(shop.name)
    expect(document.at_css(".directory-affiliations")).to be_nil
    expect(document.at_css(".directory-record__social-heading").text).to eq("Instagram")
    instagram = document.at_css(".directory-record__instagram")
    expect(instagram.text).to eq("@river.stone")
    expect(instagram["href"]).to eq("https://instagram.com/river.stone")
    expect(instagram["class"].split).not_to include("btn")
  end

  it "links profile specializations and neighborhoods to matching people" do
    get "/directory/people/#{person.id}/#{person.slug}"

    links =
      Nokogiri
        .HTML5(response.body)
        .css(".directory-tags a")
        .to_h { |link| [link.text, link["href"]] }
    expect(links.fetch("Fine line")).to include("kind=people", "specialization=#{fine_line.slug}")
    expect(links.fetch("Mississippi")).to include("kind=people", "neighborhood=#{mississippi.slug}")

    links.each_value do |href|
      get href
      expect(response.status).to eq(200)
      names = Nokogiri.HTML5(response.body).css(".directory-card__title").map(&:text)
      expect(names).to include(person.name)
      expect(names).not_to include(other_person.name)
    end
  end

  it "keeps shop affiliations below the profile and links neighborhoods to matching shops" do
    get "/directory/shops/#{shop.id}/#{shop.slug}"

    document = Nokogiri.HTML5(response.body)
    expect(document.at_css(".directory-record__header .directory-affiliations")).to be_nil
    expect(document.at_css(".directory-affiliations").text).to include(person.name)
    href = document.at_css(".directory-tags a")["href"]
    expect(href).to include("kind=shops", "neighborhood=#{mississippi.slug}")

    get href
    expect(response.status).to eq(200)
    expect(Nokogiri.HTML5(response.body).css(".directory-card__title").map(&:text)).to include(
      shop.name,
    )
  end

  it "groups a located profile and its map in the responsive layout" do
    get "/directory/people/#{person.id}/#{person.slug}"

    layout = Nokogiri.HTML5(response.body).at_css(".directory-record__layout--with-map")
    expect(layout.element_children.map { |element| element["class"] }).to include(
      "directory-record__article",
      "directory-map",
    )
  end

  it "does not reserve a map column for an unlocated profile" do
    get "/directory/people/#{other_person.id}/#{other_person.slug}"

    document = Nokogiri.HTML5(response.body)
    expect(document.at_css(".directory-record__layout > .directory-record__article")).to be_present
    expect(document.at_css(".directory-record__layout--with-map")).to be_nil
    expect(document.at_css(".directory-map")).to be_nil
  end

  def json_ld
    JSON.parse(Nokogiri.HTML5(response.body).at_css('script[type="application/ld+json"]').text)
  end

  def map_pins
    JSON.parse(Nokogiri.HTML5(response.body).at_css(".directory-map__data").text)
  end
end
