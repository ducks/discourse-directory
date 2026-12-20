# frozen_string_literal: true

RSpec.describe DiscourseDirectory::AdminController do
  fab!(:admin)
  fab!(:user)

  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_instagram_sync_enabled = true
  end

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
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", neighborhood:)

    post "/directory/manage/people",
         params: {
           entry: {
             name: "River Stone",
             bio_raw: "Botanical **tattooing**.",
             instagram_handle: "@river.stone",
             booking_url: "https://example.com/book",
             active: "1",
           },
           specialization_ids: [specialization.id],
           shop_ids: [shop.id],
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

    post "/directory/manage/people", params: { entry: { name: "River Stone", image:, active: "1" } }

    entry = DiscourseDirectory::Entry.last
    expect(response).to redirect_to("/directory/manage")
    expect(entry.image_upload).to be_present
    expect(UploadReference.exists?(upload: entry.image_upload, target: entry)).to eq(true)

    post "/directory/manage/people/#{entry.id}",
         params: {
           entry: {
             name: entry.name,
             active: "1",
           },
           remove_image: "1",
         }

    expect(entry.reload.image_upload).to be_nil
  end

  it "shows map status on the staff dashboard and shop edit page" do
    sign_in(admin)
    shop =
      DiscourseDirectory::Shop.create!(
        name: "Missing shop",
        address: "Unknown address",
        geocoding_error: "not_found",
      )

    get "/directory/manage"
    expect(response.body).to include("Address not found.")

    get "/directory/manage/shops/#{shop.id}/edit"
    expect(response.body).to include("Address not found.")

    post "/directory/manage/shops/#{shop.id}", params: { shop: { address: "New address" } }
    expect(shop.reload.geocoding_error).to eq("")
    get "/directory/manage/shops/#{shop.id}/edit"
    expect(response.body).to include("Waiting for an address lookup.")

    shop.update!(geocoding_error: "failed")
    get "/directory/manage/shops/#{shop.id}/edit"
    expect(response.body).to include("Address lookup failed.")

    shop.update!(geocoding_error: "", latitude: 45.5, longitude: -122.6)
    get "/directory/manage/shops/#{shop.id}/edit"
    expect(response.body).to include("Located on map")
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
             website_url: "https://example.com",
           },
         }

    expect(response).to redirect_to("/directory/manage")
    expect(shop.reload).to have_attributes(
      name: "New Name",
      active: false,
      instagram_handle: "new.shop",
    )
  end

  it "requires a confirmation page before permanently deleting a record" do
    sign_in(admin)
    entry = DiscourseDirectory::Entry.create!(name: "River Stone")

    get "/directory/manage/people/#{entry.id}/delete"

    expect(response.status).to eq(200)
    expect(response.body).to include("Delete River Stone?", "cannot be undone")
    expect(DiscourseDirectory::Entry.exists?(entry.id)).to eq(true)

    delete "/directory/manage/people/#{entry.id}"

    expect(response).to redirect_to("/directory/manage")
    expect(DiscourseDirectory::Entry.exists?(entry.id)).to eq(false)
  end

  it "lets staff curate districts and group neighborhoods under them" do
    sign_in(admin)
    SiteSetting.discourse_directory_district_label = "Quadrant"
    SiteSetting.discourse_directory_district_label_plural = "Quadrants"
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", address: "1 SE Stark St")

    post "/directory/manage/districts", params: { name: "SE", prefix: "se", sort_order: "2" }
    expect(response).to redirect_to("/directory/manage")
    district = DiscourseDirectory::District.last
    expect(district).to have_attributes(name: "SE", prefix: "SE", sort_order: 2)
    expect(shop.reload.district).to eq(district)

    post "/directory/manage/districts", params: { name: "Southeast", prefix: "SE" }
    expect(flash[:alert]).to be_present

    post "/directory/manage/neighborhoods", params: { name: "Sellwood", district_id: district.id }
    neighborhood = DiscourseDirectory::Neighborhood.last
    expect(neighborhood.district).to eq(district)

    post "/directory/manage/neighborhoods/#{neighborhood.id}", params: { district_id: "" }
    expect(neighborhood.reload.district).to be_nil

    get "/directory/manage"
    expect(response.body).to include("Quadrants", "SE")
    get "/directory/manage/shops/#{shop.id}/edit"
    expect(response.body).to include(%(name="shop[district_id]"))

    post "/directory/manage/shops/#{shop.id}",
         params: {
           shop: {
             name: shop.name,
             address: "1 E Burnside St",
             district_id: district.id,
             active: "1",
           },
         }
    expect(shop.reload.district).to eq(district)

    delete "/directory/manage/districts/#{district.id}"
    expect(DiscourseDirectory::District.exists?(district.id)).to eq(false)
    expect(shop.reload.district).to be_nil
  end

  it "keeps district management staff-only" do
    sign_in(user)

    post "/directory/manage/districts", params: { name: "SE", prefix: "SE" }

    expect(response.status).to eq(403)
    expect(DiscourseDirectory::District.count).to eq(0)
  end

  it "refuses to remove taxonomy that is still assigned" do
    sign_in(admin)
    neighborhood = DiscourseDirectory::Neighborhood.create!(name: "Mississippi")
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", neighborhood: neighborhood)

    delete "/directory/manage/neighborhoods/#{neighborhood.id}"

    expect(response).to redirect_to("/directory/manage")
    expect(DiscourseDirectory::Neighborhood.exists?(neighborhood.id)).to eq(true)
    expect(shop.reload.neighborhood).to eq(neighborhood)
  end

  it "shows Instagram synchronization status on the dashboard" do
    sign_in(admin)
    DiscourseDirectory::Entry.create!(
      name: "Damn Zippy",
      instagram_handle: "damn_zippy",
      instagram_profile_name: "Yam Yippy",
      instagram_synced_at: 5.minutes.ago,
    )
    DiscourseDirectory::Shop.create!(
      name: "Heart Eyes Tattoo",
      instagram_handle: "heart_eyes_tattoo",
      instagram_sync_error: "Instagram throttled the request",
    )
    DiscourseDirectory::Entry.create!(name: "No Instagram")

    get "/directory/manage"

    expect(response.status).to eq(200)
    expect(response.body).to include(
      "@damn_zippy",
      "Yam Yippy",
      "Last synced",
      "@heart_eyes_tattoo",
      "Last sync failed",
      "Instagram throttled the request",
      "Instagram is not configured",
      "Sync now",
    )
  end

  it "lets staff enqueue an Instagram synchronization" do
    sign_in(admin)
    entry = DiscourseDirectory::Entry.create!(name: "Damn Zippy", instagram_handle: "damn_zippy")

    Sidekiq::Testing.fake! do
      Jobs.run_later!
      jobs = Jobs::DiscourseDirectory::SyncInstagramProfile.jobs
      jobs.clear

      post "/directory/manage/people/#{entry.id}/sync-instagram"

      expect(response).to redirect_to("/directory/manage")
      expect(response.status).to eq(303)
      expect(jobs.length).to eq(1)
      expect(jobs.first.dig("args", 0)).to include(
        "record_type" => entry.class.name,
        "record_id" => entry.id,
        "manual" => true,
      )
    end
  end

  it "tells staff when Instagram sync is paused and when a profile retries" do
    SiteSetting.discourse_directory_instagram_sync_enabled = true
    sign_in(admin)
    entry = DiscourseDirectory::Entry.create!(name: "Damn Zippy", instagram_handle: "damn_zippy")
    entry.update_columns(instagram_sync_error: "gone", instagram_sync_retry_at: 3.days.from_now)

    get "/directory/manage"
    expect(response.body).not_to include("Instagram sync is paused")
    expect(response.body).to include("Next try in")

    DiscourseDirectory::InstagramSyncPause.trip!("Instagram asked for a login")
    get "/directory/manage"

    expect(response.body).to include("Instagram sync is paused until")
    expect(response.body).to include("Instagram asked for a login")
  end

  it "does not enqueue a synchronization without an Instagram handle" do
    sign_in(admin)
    shop = DiscourseDirectory::Shop.create!(name: "No Instagram")

    Sidekiq::Testing.fake! do
      Jobs.run_later!
      jobs = Jobs::DiscourseDirectory::SyncInstagramProfile.jobs
      jobs.clear

      post "/directory/manage/shops/#{shop.id}/sync-instagram"

      expect(response).to redirect_to("/directory/manage")
      expect(response.status).to eq(303)
      expect(jobs).to be_empty
    end
  end

  it "rejects non-staff users" do
    sign_in(user)

    post "/directory/manage/people.json", params: { entry: { name: "Nope" } }

    expect(response.status).to eq(403)
    expect(DiscourseDirectory::Entry).not_to exist
  end

  it "rejects non-staff Instagram synchronization requests" do
    sign_in(user)
    entry = DiscourseDirectory::Entry.create!(name: "Damn Zippy", instagram_handle: "damn_zippy")

    post "/directory/manage/people/#{entry.id}/sync-instagram"

    expect(response.status).to eq(403)
  end
end
