# frozen_string_literal: true

RSpec.describe "Directory photos" do
  fab!(:admin)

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

  describe "shop photos" do
    let!(:shop) { DiscourseDirectory::Shop.create!(name: "Heart Eyes Tattoo") }

    before { sign_in(admin) }

    it "lets staff upload a photo that wins over Instagram, and remove it" do
      instagram = Fabricate(:image_upload)
      shop.update!(instagram_image_upload: instagram)

      post "/directory/manage/shops/#{shop.id}",
           params: {
             shop: {
               name: shop.name,
               image:,
               active: "1",
             },
           }
      expect(response).to redirect_to("/directory/manage")

      upload = shop.reload.image_upload
      expect(upload).to be_present
      expect(shop.display_image_upload).to eq(upload)
      expect(UploadReference.where(target: shop).pluck(:upload_id)).to contain_exactly(
        upload.id,
        instagram.id,
      )

      get "/directory/shops/#{shop.id}/#{shop.slug}"
      expect(page.at(".directory-record__image")["src"]).to include(upload.sha1)
      get "/directory", params: { kind: "shops" }
      expect(page.at(".directory-card__image")["src"]).to include(upload.sha1)

      post "/directory/manage/shops/#{shop.id}",
           params: {
             shop: {
               name: shop.name,
               active: "1",
             },
             remove_image: "1",
           }
      expect(shop.reload.image_upload).to be_nil
      expect(shop.display_image_upload).to eq(instagram)
    end

    it "refuses files that are not images" do
      file = Rack::Test::UploadedFile.new(file_from_fixtures("small.pdf", "pdf"))

      post "/directory/manage/shops/#{shop.id}",
           params: {
             shop: {
               name: shop.name,
               image: file,
               active: "1",
             },
           }

      expect(response.status).to eq(422)
      expect(page.at(".directory-notice").text).to include("must be an image")
      expect(shop.reload.image_upload).to be_nil
    end
  end

  describe "join request photos" do
    let(:fields) { { name: "Ash Ramp", contact_email: "ash@example.com" } }

    it "keeps the photo with the request and moves it to the approved entry" do
      post "/directory/join", params: { join_request: fields.merge(image:) }

      join_request = DiscourseDirectory::JoinRequest.last
      upload = join_request.image_upload
      expect(upload).to be_present
      expect(UploadReference.exists?(upload:, target: join_request)).to eq(true)

      sign_in(admin)
      get "/directory/manage"
      expect(page.at(".directory-join-request__photo")["src"]).to include(upload.sha1)

      post "/directory/manage/join-requests/#{join_request.id}/approve"
      entry = DiscourseDirectory::Entry.find_by(name: "Ash Ramp")
      expect(entry.image_upload).to eq(upload)
      expect(UploadReference.where(upload:).pluck(:target_type)).to eq(
        ["DiscourseDirectory::Entry"],
      )
    end

    it "drops the photo's reference when the request is rejected" do
      post "/directory/join", params: { join_request: fields.merge(image:) }
      join_request = DiscourseDirectory::JoinRequest.last
      upload = join_request.image_upload

      sign_in(admin)
      delete "/directory/manage/join-requests/#{join_request.id}"

      expect(UploadReference.exists?(upload:)).to eq(false)
    end

    it "uploads nothing when the rest of the form is invalid" do
      expect {
        post "/directory/join",
             params: {
               join_request: fields.merge(contact_email: "nope", image:),
             }
      }.not_to change { Upload.count }

      expect(response.status).to eq(422)
    end
  end
end
