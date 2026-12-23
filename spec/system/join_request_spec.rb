# frozen_string_literal: true

RSpec.describe "Asking to be listed" do
  fab!(:admin)
  let!(:foster) { DiscourseDirectory::Neighborhood.create!(name: "Foster-Powell") }
  let!(:fineline) { DiscourseDirectory::Specialization.create!(name: "Fine line") }

  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_join_requests_enabled = true
    Jobs.run_immediately!
    # Approving a shop with an address queues geocoding, which runs inline here.
    stub_request(:get, %r{\Ahttps://nominatim\.openstreetmap\.org/search}).to_return(
      body: '[{"lat":"45.5046","lon":"-122.6205"}]',
    )
  end

  def staff_messages
    Topic
      .private_messages
      .joins(:topic_allowed_groups)
      .where(topic_allowed_groups: { group_id: Group::AUTO_GROUPS[:staff] })
  end

  def publish(path)
    visit path
    check "Active"
    click_button "Save"
  end

  it "goes from the public form through the staff queue onto the directory" do
    visit "/directory"
    click_link "Ask to be listed"

    # The person part starts ticked; the shop part shows only once ticked.
    expect(page).to have_css(".directory-join__person", visible: :visible)
    expect(page).to have_no_css(".directory-join__shop", visible: :visible)
    check "My shop"
    expect(page).to have_css(".directory-join__shop", visible: :visible)

    fill_in "Your name", with: "Robin Vale"
    fill_in "join_request[contact_email]", with: "robin@example.com"
    fill_in "Shop name", with: "Night Shift Studio"
    fill_in "Pronouns", with: "they/them"
    attach_file "join_request[image]", file_from_fixtures("logo.png").path
    fill_in "join_request[instagram_handle]", with: "@robinvale"
    select "Foster-Powell", from: "join_request[neighborhood_id]"
    check "Fine line"
    fill_in "join_request[shop_address]", with: "1234 SE Division St"
    select "Yes", from: "join_request[shop_step_free_entrance]"
    click_button "Send request"

    expect(page).to have_css("h1", text: "Request sent")
    expect(staff_messages.count).to eq(1)
    expect(DiscourseDirectory::Entry.count).to eq(0)

    sign_in(admin)
    visit "/directory/manage"
    request_card = find(".directory-join-request", text: "Robin Vale")
    expect(request_card).to have_text("they/them")
    expect(request_card).to have_text("Night Shift Studio")
    expect(request_card).to have_text("Step-free entrance")
    expect(request_card).to have_css("img.directory-join-request__photo", count: 1)
    request_card.click_button "Approve"

    entry = DiscourseDirectory::Entry.find_by!(name: "Robin Vale")
    shop = DiscourseDirectory::Shop.find_by!(name: "Night Shift Studio")
    expect(page).to have_current_path("/directory/manage/people/#{entry.id}/edit")
    expect(DiscourseDirectory::JoinRequest.count).to eq(0)

    # Approved records stay hidden until staff publish them.
    visit "/directory"
    expect(page).to have_no_css(".directory-card", text: "Robin Vale")

    publish("/directory/manage/people/#{entry.id}/edit")
    publish("/directory/manage/shops/#{shop.id}/edit")

    visit "/directory"
    card = find(".directory-card", text: "Robin Vale")
    expect(card).to have_text("they/them")
    expect(card).to have_text("Foster-Powell")
    expect(card).to have_text("Fine line")

    card.click_link
    expect(page).to have_text("Night Shift Studio")
  end

  it "publishes nothing when staff reject a request" do
    visit "/directory/join"
    fill_in "Your name", with: "Bo Stair"
    fill_in "join_request[contact_email]", with: "bo@example.com"
    click_button "Send request"
    expect(page).to have_css("h1", text: "Request sent")

    sign_in(admin)
    visit "/directory/manage"
    find(".directory-join-request", text: "Bo Stair").click_button "Reject"

    expect(page).to have_no_css(".directory-join-request")
    expect(DiscourseDirectory::JoinRequest.count).to eq(0)
    expect(DiscourseDirectory::Entry.count).to eq(0)
  end
end
