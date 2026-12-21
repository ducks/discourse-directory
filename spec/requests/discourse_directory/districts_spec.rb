# frozen_string_literal: true

RSpec.describe DiscourseDirectory::DirectoryController do
  let!(:se) { DiscourseDirectory::District.create!(name: "SE", prefix: "SE") }
  let!(:ne) { DiscourseDirectory::District.create!(name: "NE", prefix: "NE", sort_order: -1) }
  let!(:montavilla) { DiscourseDirectory::Neighborhood.create!(name: "Montavilla", district: se) }
  let!(:sellwood) { DiscourseDirectory::Neighborhood.create!(name: "Sellwood", district: se) }
  let!(:unsorted) { DiscourseDirectory::Neighborhood.create!(name: "Unsorted") }
  # Montavilla straddles Burnside: one shop on each side of it.
  let!(:stark_shop) do
    DiscourseDirectory::Shop.create!(
      name: "Stark Street Tattoo",
      address: "8000 SE Stark St",
      neighborhood: montavilla,
    )
  end
  let!(:glisan_shop) do
    DiscourseDirectory::Shop.create!(
      name: "Glisan Street Tattoo",
      address: "8000 NE Glisan St",
      neighborhood: montavilla,
    )
  end
  let!(:stark_artist) { DiscourseDirectory::Entry.create!(name: "Ash Stark", shops: [stark_shop]) }
  let!(:glisan_artist) do
    DiscourseDirectory::Entry.create!(name: "Bo Glisan", shops: [glisan_shop])
  end
  let!(:sellwood_artist) do
    DiscourseDirectory::Entry.create!(name: "Cy Sellwood", neighborhood: sellwood)
  end
  let!(:unsorted_artist) do
    DiscourseDirectory::Entry.create!(name: "Di Unsorted", neighborhood: unsorted)
  end

  before { SiteSetting.discourse_directory_enabled = true }

  def card_names
    Nokogiri.HTML5(response.body).css(".directory-card__title").map(&:text)
  end

  it "matches shops by their address and people by their shop or neighborhood" do
    get "/directory", params: { district: [se.slug] }
    expect(card_names).to contain_exactly(stark_artist.name, sellwood_artist.name)

    get "/directory", params: { kind: "shops", district: [ne.slug] }
    expect(card_names).to contain_exactly(glisan_shop.name)

    get "/directory", params: { neighborhood: [montavilla.slug] }
    expect(card_names).to contain_exactly(stark_artist.name, glisan_artist.name)
  end

  it "places shops without a district prefix by their neighborhood" do
    hosford = DiscourseDirectory::Neighborhood.create!(name: "Hosford-Abernethy", district: se)
    plain_shop =
      DiscourseDirectory::Shop.create!(
        name: "Clinton Street Tattoo",
        address: "2600 Clinton Street",
        neighborhood: hosford,
      )
    DiscourseDirectory::Entry.create!(name: "Ed Clinton", shops: [plain_shop])

    get "/directory", params: { kind: "shops", district: [se.slug] }
    expect(card_names).to contain_exactly(stark_shop.name, plain_shop.name)

    # Glisan's address prefix outranks Montavilla's grouping under SE.
    expect(card_names).not_to include(glisan_shop.name)

    get "/directory", params: { district: [se.slug] }
    expect(card_names).to include("Ed Clinton")

    get "/directory/shops/#{plain_shop.id}/#{plain_shop.slug}"
    expect(Nokogiri.HTML5(response.body).css(".directory-tags a").map(&:text)).to eq(
      %w[Hosford-Abernethy SE],
    )
  end

  it "combines districts and neighborhoods within the place filter" do
    get "/directory", params: { district: [ne.slug], neighborhood: [unsorted.slug] }
    expect(card_names).to contain_exactly(glisan_artist.name, unsorted_artist.name)

    get "/directory", params: { district: ["nope"] }
    expect(card_names).to be_empty
  end

  it "groups neighborhoods under their district in the filter" do
    get "/directory", params: { district: [se.slug], neighborhood: [unsorted.slug] }

    document = Nokogiri.HTML5(response.body)
    groups =
      document
        .css(".directory-multi-filter__group")
        .map do |group|
          group.css(".directory-multi-filter__heading, label").map { |node| node.text.squish }
        end
    expect(groups).to eq(
      [["All of NE"], ["All of SE", "Montavilla", "Sellwood"], ["Other neighborhoods", "Unsorted"]],
    )
    expect(document.css("input[name='district[]'][checked]").map { |input| input["value"] }).to eq(
      [se.slug],
    )
    expect(document.at_css("[aria-describedby='directory-neighborhood-label']").text.strip).to eq(
      "2 areas",
    )
  end

  it "keeps the place filter in pagination and view links" do
    get "/directory", params: { district: [se.slug] }

    href = Nokogiri.HTML5(response.body).at_css("[data-directory-view='map']")["href"]
    expect(CGI.unescape(href)).to include("district[]=#{se.slug}")
  end

  it "labels cards and profiles with the district from the address" do
    get "/directory", params: { kind: "shops" }
    places =
      Nokogiri
        .HTML5(response.body)
        .css(".directory-card")
        .to_h do |card|
          [
            card.at_css(".directory-card__title").text,
            card.at_css(".directory-card__location").text,
          ]
        end
    expect(places).to include(
      stark_shop.name => "Montavilla, SE",
      glisan_shop.name => "Montavilla, NE",
    )

    get "/directory"
    expect(Nokogiri.HTML5(response.body).text).to include("Sellwood, SE")

    get "/directory/shops/#{glisan_shop.id}/#{glisan_shop.slug}"
    links =
      Nokogiri
        .HTML5(response.body)
        .css(".directory-tags a")
        .to_h { |link| [link.text, link["href"]] }
    expect(links.fetch("NE")).to include("kind=shops", "district=#{ne.slug}")
  end

  it "puts the city in a shop's structured address when set" do
    SiteSetting.discourse_directory_city = "Portland"

    get "/directory/shops/#{stark_shop.id}/#{stark_shop.slug}"

    data =
      JSON.parse(Nokogiri.HTML5(response.body).at_css('script[type="application/ld+json"]').text)
    expect(data.fetch("address")).to eq(
      "@type" => "PostalAddress",
      "streetAddress" => stark_shop.address,
      "addressLocality" => "Portland",
    )
  end
end
