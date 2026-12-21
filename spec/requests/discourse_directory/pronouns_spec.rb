# frozen_string_literal: true

RSpec.describe "Directory pronouns" do
  fab!(:admin)
  let!(:entry) { DiscourseDirectory::Entry.create!(name: "Ash Ramp", pronouns: "they/them") }

  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_join_requests_enabled = true
  end

  def page
    Nokogiri.HTML5(response.body)
  end

  it "shows them with the name on the card and the person page" do
    get "/directory"
    expect(page.at(".directory-card__pronouns").text).to eq("they/them")

    get "/directory/people/#{entry.id}/#{entry.slug}"
    expect(page.at(".directory-record__pronouns").text).to eq("they/them")

    entry.update!(pronouns: "")
    get "/directory/people/#{entry.id}/#{entry.slug}"
    expect(page.at(".directory-record__pronouns")).to be_nil
  end

  it "lets staff set them" do
    sign_in(admin)

    post "/directory/manage/people/#{entry.id}",
         params: {
           entry: {
             name: entry.name,
             pronouns: "she/her",
             active: "1",
           },
         }

    expect(entry.reload.pronouns).to eq("she/her")
  end

  it "carries a requester's pronouns into the approved entry, only when listing them" do
    post "/directory/join",
         params: {
           join_request: {
             name: "Bo Stair",
             contact_email: "bo@example.com",
             pronouns: " he/they ",
           },
         }

    sign_in(admin)
    get "/directory/manage"
    expect(page.at(".directory-join-request").text).to include("he/they")

    post "/directory/manage/join-requests/#{DiscourseDirectory::JoinRequest.last.id}/approve"
    expect(DiscourseDirectory::Entry.find_by(name: "Bo Stair").pronouns).to eq("he/they")

    post "/directory/join",
         params: {
           join_request: {
             name: "Cy Shop",
             contact_email: "cy@example.com",
             pronouns: "she/her",
             list_person: "0",
             list_shop: "1",
             shop_name: "Cy's Studio",
           },
         }
    expect(DiscourseDirectory::JoinRequest.last.pronouns).to eq("")
  end
end
