# frozen_string_literal: true

RSpec.describe DiscourseDirectory::InstagramProfileSyncer do
  fab!(:image_upload)

  let(:entry) do
    DiscourseDirectory::Entry.create!(
      name: "Damn Zippy",
      bio_raw: "Curated biography",
      instagram_handle: "damn_zippy"
    )
  end
  let(:client) { mock }
  let(:profile) do
    DiscourseDirectory::InstagramClient::Profile.new(
      name: "Yam Yippy",
      bio: "Current Instagram biography",
      image_url: "https://cdn.example.com/profile.jpg"
    )
  end

  it "updates cached profile data without replacing curated fields" do
    client.expects(:profile).with("damn_zippy").returns(profile)
    client
      .expects(:download_image)
      .with(profile, "damn_zippy")
      .returns(image_upload)

    expect(described_class.sync(entry, client:)).to eq(true)

    expect(entry.reload).to have_attributes(
      name: "Damn Zippy",
      bio_raw: "Curated biography",
      instagram_profile_name: "Yam Yippy",
      instagram_bio: "Current Instagram biography",
      instagram_image_upload: image_upload,
      instagram_sync_error: ""
    )
    expect(entry.instagram_synced_at).to be_present
    expect(UploadReference.exists?(upload: image_upload, target: entry)).to eq(
      true
    )
  end

  it "preserves the last successful data when Instagram fails" do
    entry.update!(
      instagram_profile_name: "Previous name",
      instagram_bio: "Previous biography",
      instagram_image_upload: image_upload,
      instagram_synced_at: 1.day.ago
    )
    client.expects(:profile).raises("Instagram throttled the request")

    expect(described_class.sync(entry, client:)).to eq(false)

    expect(entry.reload).to have_attributes(
      instagram_profile_name: "Previous name",
      instagram_bio: "Previous biography",
      instagram_image_upload: image_upload,
      instagram_sync_error: "Instagram throttled the request"
    )
  end
end
