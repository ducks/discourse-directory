# frozen_string_literal: true

RSpec.describe DiscourseDirectory::AdminController do
  fab!(:admin)
  fab!(:user)

  before { SiteSetting.discourse_directory_enabled = true }

  it "renders the staff management and record forms" do
    sign_in(admin)
    entry = DiscourseDirectory::Entry.create!(name: "River Stone")
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo")

    get "/directory/manage"
    expect(response.status).to eq(200)
    expect(response.body).to include(entry.name, shop.name)

    get "/directory/manage/people/#{entry.id}/edit"
    expect(response.status).to eq(200)
    expect(response.body).to include("Edit tradesperson")

    get "/directory/manage/shops/#{shop.id}/edit"
    expect(response.status).to eq(200)
    expect(response.body).to include("Edit shop")
  end

  it "allows staff to curate taxonomy and directory records" do
    sign_in(admin)

    post "/directory/manage/neighborhoods", params: { name: "Mississippi" }
    post "/directory/manage/specializations", params: { name: "Fine line" }

    neighborhood = DiscourseDirectory::Neighborhood.last
    specialization = DiscourseDirectory::Specialization.last
    shop =
      DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", neighborhood:)

    post "/directory/manage/people",
         params: {
           entry: {
             name: "River Stone",
             bio_raw: "Botanical **tattooing**.",
             instagram_handle: "@river.stone",
             booking_url: "https://example.com/book",
             active: "1"
           },
           specialization_ids: [specialization.id],
           shop_ids: [shop.id]
         }

    entry = DiscourseDirectory::Entry.last
    expect(response).to redirect_to("/directory/manage")
    expect(response.status).to eq(303)
    expect(entry.name).to eq("River Stone")
    expect(entry.bio_cooked).to include("<strong>tattooing</strong>")
    expect(entry.shops).to contain_exactly(shop)
    expect(entry.specializations).to contain_exactly(specialization)
  end

  it "lets staff upload and remove a person's image" do
    sign_in(admin)
    image = Rack::Test::UploadedFile.new(file_from_fixtures("logo.png"))

    post "/directory/manage/people",
         params: {
           entry: {
             name: "River Stone",
             image:,
             active: "1"
           }
         }

    entry = DiscourseDirectory::Entry.last
    expect(response).to redirect_to("/directory/manage")
    expect(entry.image_upload).to be_present
    expect(
      UploadReference.exists?(upload: entry.image_upload, target: entry)
    ).to eq(true)

    post "/directory/manage/people/#{entry.id}",
         params: {
           entry: {
             name: entry.name,
             active: "1"
           },
           remove_image: "1"
         }

    expect(entry.reload.image_upload).to be_nil
  end

  it "lets staff update a shop" do
    sign_in(admin)
    shop = DiscourseDirectory::Shop.create!(name: "Old Name")

    post "/directory/manage/shops/#{shop.id}",
         params: {
           shop: {
             name: "New Name",
             active: "0",
             instagram_handle: "@new.shop",
             website_url: "https://example.com"
           }
         }

    expect(response).to redirect_to("/directory/manage")
    expect(shop.reload).to have_attributes(
      name: "New Name",
      active: false,
      instagram_handle: "new.shop"
    )
  end

  it "rejects non-staff users" do
    sign_in(user)

    post "/directory/manage/people.json", params: { entry: { name: "Nope" } }

    expect(response.status).to eq(403)
    expect(DiscourseDirectory::Entry).not_to exist
  end
end
