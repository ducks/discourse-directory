# frozen_string_literal: true

RSpec.describe Jobs::DiscourseDirectory::NotifyJoinRequest do
  fab!(:admin)

  before { SiteSetting.discourse_directory_enabled = true }

  def staff_messages
    Topic
      .private_messages
      .joins(:topic_allowed_groups)
      .where(topic_allowed_groups: { group_id: Group::AUTO_GROUPS[:staff] })
  end

  it "is queued for each new request" do
    expect_enqueued_with(job: Jobs::DiscourseDirectory::NotifyJoinRequest) do
      DiscourseDirectory::JoinRequest.create!(name: "Ash Ramp", contact_email: "ash@example.com")
    end
  end

  it "messages staff once an hour without naming the requester" do
    Jobs.run_immediately!
    DiscourseDirectory::JoinRequest.create!(name: "Ash Ramp", contact_email: "ash@example.com")
    DiscourseDirectory::JoinRequest.create!(name: "Bo Stair", contact_email: "bo@example.com")

    expect(staff_messages.count).to eq(1)
    raw = staff_messages.first.first_post.raw
    expect(raw).to include("#{Discourse.base_url}/directory/manage")
    expect(raw).not_to include("Ash", "ash@example.com", "Bo Stair")
    expect(admin.notifications.where(topic_id: staff_messages.first.id)).to exist
  end

  it "sends nothing once the queue has been cleared" do
    described_class.new.execute({})

    expect(staff_messages.count).to eq(0)
  end
end
