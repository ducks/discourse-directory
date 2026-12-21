# frozen_string_literal: true

RSpec.describe "Directory join requests" do
  fab!(:admin)
  let!(:foster) { DiscourseDirectory::Neighborhood.create!(name: "Foster-Powell") }
  let!(:fineline) { DiscourseDirectory::Specialization.create!(name: "Fine line") }
  let!(:shop) { DiscourseDirectory::Shop.create!(name: "Heart Eyes Tattoo") }

  let(:request_params) do
    {
      join_request: {
        name: "Ash Ramp",
        contact_email: "ash@example.com",
        instagram_handle: "@ash.ink",
        booking_url: "https://example.com/book",
        shop_name: "heart eyes tattoo",
        neighborhood_id: foster.id,
        specialization_ids: [fineline.id, -1],
        message: "Two years at Heart Eyes.",
      },
    }
  end

  before do
    SiteSetting.discourse_directory_enabled = true
    SiteSetting.discourse_directory_join_requests_enabled = true
  end

  def page
    Nokogiri.HTML5(response.body)
  end

  it "is hidden unless enabled" do
    SiteSetting.discourse_directory_join_requests_enabled = false

    get "/directory/join"
    expect(response.status).to eq(404)
    post "/directory/join", params: request_params
    expect(response.status).to eq(404)

    get "/directory"
    expect(page.at(".directory-footer a[href='/directory/join']")).to be_nil
  end

  it "queues a request without publishing anything" do
    get "/directory"
    expect(page.at(".directory-footer a[href='/directory/join']")).to be_present

    get "/directory/join"
    expect(response.status).to eq(200)

    expect { post "/directory/join", params: request_params }.to change {
      DiscourseDirectory::JoinRequest.count
    }.by(1)
    expect(response.status).to eq(200)
    expect(response.body).to include("Request sent")
    expect(DiscourseDirectory::Entry.count).to eq(0)

    expect(DiscourseDirectory::JoinRequest.last).to have_attributes(
      instagram_handle: "ash.ink",
      neighborhood_id: foster.id,
      specialization_ids: [fineline.id],
    )
  end

  it "shows errors and keeps what was typed" do
    post "/directory/join",
         params: {
           join_request: request_params[:join_request].merge(contact_email: "nope"),
         }

    expect(response.status).to eq(422)
    expect(page.at(".directory-notice").text).to include("Contact email")
    expect(page.at("input[name='join_request[name]']")["value"]).to eq("Ash Ramp")
    expect(DiscourseDirectory::JoinRequest.count).to eq(0)
  end

  it "drops honeypot submissions behind the same thanks page" do
    post "/directory/join", params: request_params.merge(company: "Spam LLC")

    expect(response.status).to eq(200)
    expect(response.body).to include("Request sent")
    expect(DiscourseDirectory::JoinRequest.count).to eq(0)
  end

  it "limits requests per connection" do
    RateLimiter.enable

    3.times { post "/directory/join", params: request_params }
    post "/directory/join", params: request_params

    expect(response.status).to eq(429)
    expect(page.at(".directory-notice").text).to include("Too many requests")
    expect(DiscourseDirectory::JoinRequest.count).to eq(3)
  end

  it "refuses new requests when the queue is full" do
    stub_const(DiscourseDirectory::JoinRequest, "MAX_PENDING", 1) do
      DiscourseDirectory::JoinRequest.create!(name: "First", contact_email: "first@example.com")

      post "/directory/join", params: request_params
    end

    expect(response.status).to eq(503)
    expect(DiscourseDirectory::JoinRequest.count).to eq(1)
  end

  it "is not available to staff actions anonymously" do
    join_request =
      DiscourseDirectory::JoinRequest.create!(name: "Ash", contact_email: "ash@example.com")

    post "/directory/manage/join-requests/#{join_request.id}/approve"
    expect(response.status).to eq(404).or eq(403)
    delete "/directory/manage/join-requests/#{join_request.id}"
    expect(DiscourseDirectory::JoinRequest.count).to eq(1)
    expect(DiscourseDirectory::Entry.count).to eq(0)
  end

  context "as staff" do
    before do
      sign_in(admin)
      post "/directory/join", params: request_params
      sign_in(admin)
    end

    let(:join_request) { DiscourseDirectory::JoinRequest.last }

    it "lists waiting requests on the management page" do
      get "/directory/manage"

      card = page.at(".directory-join-request")
      expect(card.at("h3").text).to eq("Ash Ramp")
      expect(card.text).to include("ash@example.com", "Fine line", "Foster-Powell")
      expect(card.text).not_to include("not in the directory")
    end

    it "approves into an inactive entry and deletes the request" do
      post "/directory/manage/join-requests/#{join_request.id}/approve"

      entry = DiscourseDirectory::Entry.last
      expect(response).to redirect_to("/directory/manage/people/#{entry.id}/edit")
      expect(entry).to have_attributes(
        name: "Ash Ramp",
        active: false,
        instagram_handle: "ash.ink",
        booking_url: "https://example.com/book",
        neighborhood_id: foster.id,
      )
      expect(entry.specializations).to contain_exactly(fineline)
      expect(entry.shops).to contain_exactly(shop)
      expect(DiscourseDirectory::JoinRequest.count).to eq(0)
    end

    it "rejects by deleting the request" do
      delete "/directory/manage/join-requests/#{join_request.id}"

      expect(response).to redirect_to("/directory/manage")
      expect(DiscourseDirectory::JoinRequest.count).to eq(0)
      expect(DiscourseDirectory::Entry.count).to eq(0)
    end
  end
end
