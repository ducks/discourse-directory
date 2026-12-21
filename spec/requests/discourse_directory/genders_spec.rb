# frozen_string_literal: true

RSpec.describe "Directory genders" do
  fab!(:admin)
  let!(:woman) { DiscourseDirectory::Gender.create!(name: "Woman") }
  let!(:nonbinary) { DiscourseDirectory::Gender.create!(name: "Nonbinary") }
  let!(:unused) { DiscourseDirectory::Gender.create!(name: "Unused") }
  let!(:fineline) { DiscourseDirectory::Specialization.create!(name: "Fine line") }
  let!(:ash) do
    DiscourseDirectory::Entry.create!(name: "Ash", genders: [woman], specializations: [fineline])
  end
  let!(:bo) { DiscourseDirectory::Entry.create!(name: "Bo", genders: [nonbinary]) }
  let!(:cy) { DiscourseDirectory::Entry.create!(name: "Cy") }

  before { SiteSetting.discourse_directory_enabled = true }

  def page
    Nokogiri.HTML5(response.body)
  end

  def card_names
    page.css(".directory-card__title").map(&:text)
  end

  it "matches any gender picked, and every other filter" do
    get "/directory", params: { gender: [woman.slug, nonbinary.slug] }
    expect(card_names).to contain_exactly("Ash", "Bo")

    get "/directory", params: { gender: [nonbinary.slug], specialization: [fineline.slug] }
    expect(card_names).to be_empty

    get "/directory", params: { gender: ["missing"] }
    expect(card_names).to be_empty
  end

  it "offers only genders someone listed has, and only for people" do
    get "/directory"
    values = page.css("input[name='gender[]']").map { |input| input["value"] }
    expect(values).to contain_exactly(woman.slug, nonbinary.slug)

    get "/directory", params: { kind: "shops", gender: [woman.slug] }
    expect(page.css("input[name='gender[]']")).to be_empty
  end

  it "links a person's genders to the filter" do
    get "/directory/people/#{ash.id}/#{ash.slug}"

    link = page.css(".directory-tags__item").find { |item| item.text == "Woman" }
    expect(link["href"]).to eq("/directory?gender=#{woman.slug}&kind=people")
  end

  it "carries what a requester picked into the approved entry" do
    SiteSetting.discourse_directory_join_requests_enabled = true

    get "/directory/join"
    expect(page.css("input[name='join_request[gender_ids][]']").size).to eq(3)

    post "/directory/join",
         params: {
           join_request: {
             name: "Di",
             contact_email: "di@example.com",
             gender_ids: [nonbinary.id, -1],
           },
         }
    join_request = DiscourseDirectory::JoinRequest.last
    expect(join_request.gender_ids).to eq([nonbinary.id])

    sign_in(admin)
    get "/directory/manage"
    expect(page.at(".directory-join-request").text).to include("Nonbinary")

    post "/directory/manage/join-requests/#{join_request.id}/approve"
    expect(DiscourseDirectory::Entry.find_by(name: "Di").genders).to contain_exactly(nonbinary)
  end

  it "lets staff curate genders and set them on a person" do
    sign_in(admin)

    post "/directory/manage/genders", params: { name: "Trans" }
    trans = DiscourseDirectory::Gender.find_by(name: "Trans")
    expect(trans).to be_present

    post "/directory/manage/people/#{cy.id}",
         params: {
           entry: {
             name: "Cy",
             active: "1",
           },
           gender_ids: [trans.id],
         }
    expect(cy.reload.genders).to contain_exactly(trans)

    delete "/directory/manage/genders/#{unused.id}"
    expect(DiscourseDirectory::Gender.exists?(unused.id)).to eq(false)
  end
end
