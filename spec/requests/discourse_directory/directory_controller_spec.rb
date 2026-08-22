# frozen_string_literal: true

RSpec.describe DiscourseDirectory::DirectoryController do
  fab!(:admin)

  let!(:mississippi) do
    DiscourseDirectory::Neighborhood.create!(name: "Mississippi")
  end
  let!(:sellwood) { DiscourseDirectory::Neighborhood.create!(name: "Sellwood") }
  let!(:fine_line) do
    DiscourseDirectory::Specialization.create!(name: "Fine line")
  end
  let!(:traditional) do
    DiscourseDirectory::Specialization.create!(name: "Traditional")
  end
  let!(:shop) do
    DiscourseDirectory::Shop.create!(
      name: "Rose City Tattoo",
      bio_raw: "A neighborhood tattoo shop.",
      neighborhood: mississippi
    )
  end
  let!(:person) do
    DiscourseDirectory::Entry.create!(
      name: "River Stone",
      bio_raw: "Fine-line and botanical tattooing.",
      instagram_handle: "river.stone",
      shops: [shop],
      specializations: [fine_line]
    )
  end
  let!(:other_person) do
    DiscourseDirectory::Entry.create!(
      name: "Sam North",
      bio_raw: "Traditional tattooing.",
      neighborhood: sellwood,
      specializations: [traditional]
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
  end

  it "switches between people and shops" do
    get "/directory", params: { kind: "shops" }

    expect(response.status).to eq(200)
    expect(response.body).to include(shop.name)
    expect(response.body).not_to include(person.name)
  end

  it "filters people by specialisation" do
    get "/directory", params: { specialization: fine_line.slug }

    expect(response.body).to include(person.name)
    expect(response.body).not_to include(other_person.name)
  end

  it "filters people by either their shop or direct neighborhood" do
    get "/directory", params: { neighborhood: mississippi.slug }
    expect(response.body).to include(person.name)
    expect(response.body).not_to include(other_person.name)

    get "/directory", params: { neighborhood: sellwood.slug }
    expect(response.body).to include(other_person.name)
    expect(response.body).not_to include(person.name)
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
    expect(response.body).to include(%("@type":"Person"))

    get "/directory/shops/#{shop.id}/#{shop.slug}"

    expect(response.status).to eq(200)
    expect(response.body).to include(person.name)
    expect(response.body).to include(%("@type":"LocalBusiness"))
  end

  it "does not expose inactive records" do
    person.update!(active: false)
    shop.update!(active: false)

    get "/directory"
    expect(response.body).not_to include(person.name)

    get "/directory/people/#{person.id}/#{person.slug}"
    expect(response.status).to eq(404)
  end
end
