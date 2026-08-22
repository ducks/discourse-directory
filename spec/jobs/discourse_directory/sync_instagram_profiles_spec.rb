# frozen_string_literal: true

RSpec.describe Jobs::DiscourseDirectory::SyncInstagramProfiles do
  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_instagram_sync_enabled = true
  end

  it "stagger-enqueues every person and shop with an Instagram handle" do
    entry =
      DiscourseDirectory::Entry.create!(
        name: "Damn Zippy",
        instagram_handle: "damn_zippy"
      )
    shop =
      DiscourseDirectory::Shop.create!(
        name: "Heart Eyes Tattoo",
        instagram_handle: "heart_eyes_tattoo"
      )
    DiscourseDirectory::Entry.create!(name: "No Instagram")

    Sidekiq::Testing.fake! do
      Jobs.run_later!
      jobs = Jobs::DiscourseDirectory::SyncInstagramProfile.jobs
      jobs.clear

      described_class.new.execute

      expect(jobs.map { |job| job.dig("args", 0, "record_type") }).to eq(
        [entry.class.name, shop.class.name]
      )
      expect(jobs.map { |job| job.dig("args", 0, "record_id") }).to eq(
        [entry.id, shop.id]
      )
      expect(jobs.first).not_to have_key("at")
      expect(jobs.second.fetch("at")).to be_within(1.second).of(
        10.seconds.from_now.to_f
      )
    end
  end
end

RSpec.describe Jobs::DiscourseDirectory::SyncInstagramProfile do
  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_instagram_sync_enabled = true
  end

  it "syncs the requested directory record" do
    entry =
      DiscourseDirectory::Entry.create!(
        name: "Damn Zippy",
        instagram_handle: "damn_zippy"
      )
    DiscourseDirectory::InstagramProfileSyncer.expects(:sync).with(entry)

    described_class.new.execute(
      record_type: entry.class.name,
      record_id: entry.id
    )
  end

  it "does not constantize an unexpected record type" do
    DiscourseDirectory::InstagramProfileSyncer.expects(:sync).never

    described_class.new.execute(record_type: "User", record_id: 1)
  end
end
