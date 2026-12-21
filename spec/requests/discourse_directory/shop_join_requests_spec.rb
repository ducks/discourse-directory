# frozen_string_literal: true

RSpec.describe "Directory join requests for shops" do
  fab!(:admin)
  let!(:woman) { DiscourseDirectory::Gender.create!(name: "Woman") }

  let(:shop_fields) do
    {
      name: "Robin Vale",
      contact_email: "robin@example.com",
      list_person: "0",
      list_shop: "1",
      shop_name: "Night Shift Studio",
      shop_address: "1234 SE Division St",
      shop_website_url: "https://nightshift.example.com",
      shop_instagram_handle: "@nightshift",
      shop_step_free_entrance: "true",
      shop_accessible_restroom: "false",
      shop_parking: "",
      shop_accessibility_notes: "Ramp at the side door.",
    }
  end

  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_join_requests_enabled = true
  end

  def image
    Rack::Test::UploadedFile.new(file_from_fixtures("logo.png"))
  end

  def page
    Nokogiri.HTML5(response.body)
  end

  it "lists a shop on its own as an inactive shop" do
    post "/directory/join", params: { join_request: shop_fields.merge(shop_image: image) }
    join_request = DiscourseDirectory::JoinRequest.last
    expect(join_request.shop_image_upload).to be_present

    sign_in(admin)
    get "/directory/manage"
    expect(page.at(".directory-join-request").text).to include(
      "Shop to list",
      "1234 SE Division St",
    )

    post "/directory/manage/join-requests/#{join_request.id}/approve"

    shop = DiscourseDirectory::Shop.find_by(name: "Night Shift Studio")
    expect(response).to redirect_to("/directory/manage/shops/#{shop.id}/edit")
    expect(shop).to have_attributes(
      active: false,
      address: "1234 SE Division St",
      website_url: "https://nightshift.example.com",
      instagram_handle: "nightshift",
      step_free_entrance: true,
      accessible_restroom: false,
      parking: nil,
      accessibility_notes: "Ramp at the side door.",
    )
    expect(shop.image_upload).to eq(join_request.shop_image_upload)
    expect(DiscourseDirectory::Entry.count).to eq(0)
  end

  it "lists both, with the person working at the new shop" do
    post "/directory/join",
         params: {
           join_request: shop_fields.merge(list_person: "1", gender_ids: [woman.id]),
         }

    sign_in(admin)
    post "/directory/manage/join-requests/#{DiscourseDirectory::JoinRequest.last.id}/approve"

    entry = DiscourseDirectory::Entry.find_by(name: "Robin Vale")
    expect(response).to redirect_to("/directory/manage/people/#{entry.id}/edit")
    expect(entry.shops.map(&:name)).to eq(["Night Shift Studio"])
    expect(entry.shops.first.active).to eq(false)
    expect(entry.genders).to contain_exactly(woman)
  end

  it "reuses a shop already in the directory" do
    existing = DiscourseDirectory::Shop.create!(name: "Night Shift Studio", address: "Old address")
    post "/directory/join", params: { join_request: shop_fields.merge(list_person: "1") }

    sign_in(admin)
    get "/directory/manage"
    expect(page.at(".directory-join-request h4 small").text).to include("already in the directory")

    post "/directory/manage/join-requests/#{DiscourseDirectory::JoinRequest.last.id}/approve"

    expect(DiscourseDirectory::Shop.count).to eq(1)
    expect(existing.reload.address).to eq("Old address")
    expect(DiscourseDirectory::Entry.find_by(name: "Robin Vale").shops).to contain_exactly(existing)
  end

  it "needs something to list, and a shop name for a shop" do
    post "/directory/join", params: { join_request: shop_fields.merge(list_shop: "0") }
    expect(response.status).to eq(422)
    expect(page.at(".directory-notice").text).to include("Choose yourself, your shop, or both")

    post "/directory/join", params: { join_request: shop_fields.merge(shop_name: "") }
    expect(response.status).to eq(422)
    expect(page.at(".directory-notice").text).to include("Shop name")

    expect(DiscourseDirectory::JoinRequest.count).to eq(0)
  end

  it "keeps nothing from a part that was not ticked" do
    expect {
      post "/directory/join",
           params: {
             join_request:
               shop_fields.merge(gender_ids: [woman.id], instagram_handle: "robin", image:),
           }
    }.not_to change { Upload.count }

    join_request = DiscourseDirectory::JoinRequest.last
    expect(join_request).to have_attributes(
      gender_ids: [],
      instagram_handle: "",
      image_upload_id: nil,
    )

    post "/directory/join",
         params: {
           join_request: shop_fields.merge(list_person: "1", list_shop: "0", shop_image: image),
         }
    join_request = DiscourseDirectory::JoinRequest.last
    expect(join_request).to have_attributes(
      shop_name: "Night Shift Studio",
      shop_address: "",
      shop_step_free_entrance: nil,
      shop_image_upload_id: nil,
    )
  end
end
