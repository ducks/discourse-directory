# frozen_string_literal: true

RSpec.describe "Directory shop accessibility" do
  let!(:ramp_shop) do
    DiscourseDirectory::Shop.create!(
      name: "Ramp Tattoo",
      step_free_entrance: true,
      accessible_restroom: true,
      parking: false,
    )
  end
  let!(:stair_shop) do
    DiscourseDirectory::Shop.create!(
      name: "Upstairs Tattoo",
      step_free_entrance: false,
      accessible_restroom: true,
    )
  end
  let!(:unchecked_shop) { DiscourseDirectory::Shop.create!(name: "Unchecked Tattoo") }
  let!(:ramp_artist) { DiscourseDirectory::Entry.create!(name: "Ash Ramp", shops: [ramp_shop]) }
  let!(:stair_artist) { DiscourseDirectory::Entry.create!(name: "Bo Stair", shops: [stair_shop]) }
  let!(:unchecked_artist) do
    DiscourseDirectory::Entry.create!(name: "Cy Unchecked", shops: [unchecked_shop])
  end

  before { SiteSetting.discourse_directory_enabled = true }

  def page
    Nokogiri.HTML5(response.body)
  end

  def card_names
    page.css(".directory-card__title").map(&:text)
  end

  it "matches only shops with every feature picked, and their people" do
    get "/directory", params: { kind: "shops", accessibility: ["accessible_restroom"] }
    expect(card_names).to contain_exactly(ramp_shop.name, stair_shop.name)

    get "/directory",
        params: {
          kind: "shops",
          accessibility: %w[accessible_restroom step_free_entrance],
        }
    expect(card_names).to contain_exactly(ramp_shop.name)

    get "/directory", params: { accessibility: ["step_free_entrance"] }
    expect(card_names).to contain_exactly(ramp_artist.name)
  end

  it "ignores features it does not know" do
    get "/directory", params: { kind: "shops", accessibility: ["helipad"] }
    expect(card_names).to contain_exactly(ramp_shop.name, stair_shop.name, unchecked_shop.name)
  end

  it "offers only features some listed shop has" do
    get "/directory"
    values = page.css("input[name='accessibility[]']").map { |input| input["value"] }
    expect(values).to eq(%w[step_free_entrance accessible_restroom])

    DiscourseDirectory::Shop.update_all(
      step_free_entrance: nil,
      accessible_restroom: nil,
      parking: nil,
    )
    get "/directory"
    expect(page.css("input[name='accessibility[]']")).to be_empty
  end

  it "shows checked features on the shop page and leaves unknown ones out" do
    ramp_shop.update!(accessibility_notes: "Ramp at the side door.")

    get "/directory/shops/#{ramp_shop.id}/#{ramp_shop.slug}"
    facts =
      page.css(".directory-record__facts div").map { |row| [row.at("dt").text, row.at("dd").text] }
    expect(facts).to eq(
      [["Step-free entrance", "Yes"], ["Accessible restroom", "Yes"], %w[Parking No]],
    )
    expect(page.at(".directory-record__accessibility-notes").text).to eq("Ramp at the side door.")

    json_ld = JSON.parse(page.at("script[type='application/ld+json']").text)
    expect(json_ld["amenityFeature"]).to include(
      { "@type" => "LocationFeatureSpecification", "name" => "Parking", "value" => false },
    )

    get "/directory/shops/#{unchecked_shop.id}/#{unchecked_shop.slug}"
    expect(page.at(".directory-record__accessibility")).to be_nil
    expect(JSON.parse(page.at("script[type='application/ld+json']").text)).not_to have_key(
      "amenityFeature",
    )
  end

  it "lets staff answer yes, no, or not checked" do
    sign_in(Fabricate(:admin))

    post "/directory/manage/shops/#{ramp_shop.id}",
         params: {
           shop: {
             name: ramp_shop.name,
             step_free_entrance: "false",
             accessible_restroom: "",
             parking: "true",
             accessibility_notes: "Street parking only.",
             active: "1",
           },
         }

    expect(ramp_shop.reload).to have_attributes(
      step_free_entrance: false,
      accessible_restroom: nil,
      parking: true,
      transit_nearby: nil,
      accessibility_notes: "Street parking only.",
    )

    get "/directory/manage/shops/#{ramp_shop.id}/edit"
    expect(page.at("select[name='shop[accessible_restroom]'] option[selected]")["value"]).to eq("")
    expect(page.at("select[name='shop[parking]'] option[selected]")["value"]).to eq("true")
  end
end
