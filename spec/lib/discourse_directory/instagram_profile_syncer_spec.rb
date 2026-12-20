# frozen_string_literal: true

RSpec.describe DiscourseDirectory::InstagramProfileSyncer do
  fab!(:image_upload)

  let(:entry) do
    DiscourseDirectory::Entry.create!(
      name: "Damn Zippy",
      bio_raw: "Curated biography",
      instagram_handle: "damn_zippy",
    )
  end
  let(:client) { mock }
  let(:profile) do
    DiscourseDirectory::InstagramClient::Profile.new(
      name: "Yam Yippy",
      bio: "Current Instagram biography",
      image_url: "https://cdn.example.com/profile.jpg",
    )
  end

  it "updates cached profile data without replacing curated fields" do
    client.expects(:profile).with("damn_zippy").returns(profile)
    client.expects(:download_image).with(profile, "damn_zippy").returns(image_upload)

    expect(described_class.sync(entry, client:)).to eq(true)

    expect(entry.reload).to have_attributes(
      name: "Damn Zippy",
      bio_raw: "Curated biography",
      instagram_profile_name: "Yam Yippy",
      instagram_bio: "Current Instagram biography",
      instagram_image_upload: image_upload,
      instagram_sync_error: "",
    )
    expect(entry.instagram_synced_at).to be_present
    expect(UploadReference.exists?(upload: image_upload, target: entry)).to eq(true)
  end

  it "preserves the last successful data when Instagram fails" do
    entry.update!(
      instagram_profile_name: "Previous name",
      instagram_bio: "Previous biography",
      instagram_image_upload: image_upload,
      instagram_synced_at: 1.day.ago,
    )
    client.expects(:profile).raises("Instagram throttled the request")

    expect(described_class.sync(entry, client:)).to eq(false)

    expect(entry.reload).to have_attributes(
      instagram_profile_name: "Previous name",
      instagram_bio: "Previous biography",
      instagram_image_upload: image_upload,
      instagram_sync_error: "Instagram throttled the request",
    )
  end

  it "keeps the last biography and image when the page leaves them out" do
    entry.update!(instagram_bio: "Previous biography", instagram_image_upload: image_upload)
    partial =
      DiscourseDirectory::InstagramClient::Profile.new(name: "Yam Yippy", bio: nil, image_url: nil)
    client.expects(:profile).returns(partial)
    client.expects(:download_image).returns(nil)

    expect(described_class.sync(entry, client:)).to eq(true)

    expect(entry.reload).to have_attributes(
      instagram_profile_name: "Yam Yippy",
      instagram_bio: "Previous biography",
      instagram_image_upload: image_upload,
    )
  end

  it "backs a failing profile off: 1, 2, 4 days, up to 28" do
    freeze_time
    client.stubs(:profile).raises(DiscourseDirectory::InstagramClient::NotFound, "gone")

    [1, 2, 4].each do |days|
      described_class.sync(entry, client:)
      expect(entry.reload.instagram_sync_retry_at).to eq_time(days.days.from_now)
    end
    expect(entry.instagram_sync_failures).to eq(3)
    expect(described_class.backoff(10)).to eq(28.days)
    expect(DiscourseDirectory::InstagramSyncPause.paused?).to eq(false)
  end

  it "clears the backoff on success" do
    entry.update_columns(instagram_sync_failures: 3, instagram_sync_retry_at: 1.day.ago)
    client.expects(:profile).returns(profile)
    client.expects(:download_image).returns(image_upload)

    described_class.sync(entry, client:)

    expect(entry.reload).to have_attributes(
      instagram_sync_failures: 0,
      instagram_sync_retry_at: nil,
    )
  end

  it "pauses all syncing when Instagram refuses, without counting it against the profile" do
    freeze_time
    client.stubs(:profile).raises(DiscourseDirectory::InstagramClient::Blocked, "HTTP 429")

    expect(described_class.sync(entry, client:)).to eq(false)

    expect(DiscourseDirectory::InstagramSyncPause.paused_until).to eq_time(1.day.from_now)
    expect(DiscourseDirectory::InstagramSyncPause.reason).to eq("HTTP 429")
    expect(entry.reload).to have_attributes(
      instagram_sync_failures: 0,
      instagram_sync_retry_at: nil,
      instagram_sync_error: "HTTP 429",
    )

    described_class.sync(entry, client:)
    expect(DiscourseDirectory::InstagramSyncPause.paused_until).to eq_time(2.days.from_now)
  end

  it "lifts the pause after a successful sync" do
    DiscourseDirectory::InstagramSyncPause.trip!("HTTP 429")
    client.expects(:profile).returns(profile)
    client.expects(:download_image).returns(image_upload)

    described_class.sync(entry, client:)

    expect(DiscourseDirectory::InstagramSyncPause.paused?).to eq(false)
  end

  it "starts a changed handle with a clean slate" do
    entry.update_columns(
      instagram_sync_failures: 4,
      instagram_sync_retry_at: 8.days.from_now,
      instagram_sync_error: "gone",
    )

    entry.update!(instagram_handle: "new_handle")

    expect(entry.reload).to have_attributes(
      instagram_sync_failures: 0,
      instagram_sync_retry_at: nil,
      instagram_sync_error: "",
    )
  end
end
