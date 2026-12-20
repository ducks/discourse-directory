# frozen_string_literal: true

RSpec.describe Jobs::DiscourseDirectory::SyncInstagramProfiles do
  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_instagram_sync_enabled = true
  end

  it "stagger-enqueues every person and shop with an Instagram handle" do
    entry = DiscourseDirectory::Entry.create!(name: "Damn Zippy", instagram_handle: "damn_zippy")
    shop =
      DiscourseDirectory::Shop.create!(
        name: "Heart Eyes Tattoo",
        instagram_handle: "heart_eyes_tattoo",
      )
    DiscourseDirectory::Entry.create!(name: "No Instagram")

    Sidekiq::Testing.fake! do
      Jobs.run_later!
      jobs = Jobs::DiscourseDirectory::SyncInstagramProfile.jobs
      jobs.clear

      described_class.new.execute

      expect(jobs.map { |job| job.dig("args", 0, "record_type") }).to eq(
        [entry.class.name, shop.class.name],
      )
      expect(jobs.map { |job| job.dig("args", 0, "record_id") }).to eq([entry.id, shop.id])
      expect(jobs.first).not_to have_key("at")
      expect(jobs.second.fetch("at")).to be_within(1.second).of(10.seconds.from_now.to_f)
    end
  end

  it "enqueues only profiles that are due" do
    due = DiscourseDirectory::Entry.create!(name: "Due", instagram_handle: "due")
    due.update_columns(instagram_synced_at: 8.days.ago)
    fresh = DiscourseDirectory::Entry.create!(name: "Fresh", instagram_handle: "fresh")
    fresh.update_columns(instagram_synced_at: 2.days.ago)
    backing_off =
      DiscourseDirectory::Entry.create!(name: "Backing off", instagram_handle: "backoff")
    backing_off.update_columns(instagram_sync_retry_at: 1.day.from_now)
    retry_now = DiscourseDirectory::Shop.create!(name: "Retry now", instagram_handle: "retry_now")
    retry_now.update_columns(instagram_sync_retry_at: 1.minute.ago)

    Sidekiq::Testing.fake! do
      Jobs.run_later!
      jobs = Jobs::DiscourseDirectory::SyncInstagramProfile.jobs
      jobs.clear

      described_class.new.execute

      expect(jobs.map { |job| job.dig("args", 0, "record_id") }).to eq([due.id, retry_now.id])
    end
  end

  it "enqueues nothing while syncing is paused" do
    DiscourseDirectory::Entry.create!(name: "Damn Zippy", instagram_handle: "damn_zippy")
    DiscourseDirectory::InstagramSyncPause.trip!("HTTP 429")

    Sidekiq::Testing.fake! do
      Jobs.run_later!
      jobs = Jobs::DiscourseDirectory::SyncInstagramProfile.jobs
      jobs.clear

      described_class.new.execute

      expect(jobs).to be_empty
    end
  end
end

RSpec.describe Jobs::DiscourseDirectory::SyncInstagramProfile do
  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_instagram_sync_enabled = true
  end

  it "syncs the requested directory record" do
    entry = DiscourseDirectory::Entry.create!(name: "Damn Zippy", instagram_handle: "damn_zippy")
    DiscourseDirectory::InstagramProfileSyncer.expects(:sync).with(entry)

    described_class.new.execute(record_type: entry.class.name, record_id: entry.id)
  end

  it "skips queued syncs while paused, but not a staff \"Sync now\"" do
    entry = DiscourseDirectory::Entry.create!(name: "Damn Zippy", instagram_handle: "damn_zippy")
    DiscourseDirectory::InstagramSyncPause.trip!("HTTP 429")
    DiscourseDirectory::InstagramProfileSyncer.expects(:sync).with(entry).once

    described_class.new.execute(record_type: entry.class.name, record_id: entry.id)
    described_class.new.execute(record_type: entry.class.name, record_id: entry.id, manual: true)
  end

  it "does not constantize an unexpected record type" do
    DiscourseDirectory::InstagramProfileSyncer.expects(:sync).never

    described_class.new.execute(record_type: "User", record_id: 1)
  end
end
