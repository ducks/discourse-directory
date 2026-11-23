# frozen_string_literal: true

RSpec.describe "Directory staff navigation", type: :request do
  fab!(:admin)
  fab!(:moderator)
  fab!(:user)

  before { SiteSetting.discourse_directory_enabled = true }

  it "keeps the native login header for anonymous visitors" do
    get "/directory"

    expect(response.status).to eq(200)
    document = Nokogiri.HTML5(response.body)
    expect(document.at_css(".d-header .login-button")).to be_present
    expect(document.at_css(".directory-header-actions")).to be_nil
  end

  it "does not expose staff actions to ordinary members" do
    sign_in(user)
    get "/directory"

    expect(response.status).to eq(200)
    expect(Nokogiri.HTML5(response.body).at_css(".directory-header-actions")).to be_nil
  end

  it "links administrators to directory management and the site admin area" do
    sign_in(admin)

    %w[/directory /directory/manage].each do |url|
      get url

      expect(response.status).to eq(200)
      document = Nokogiri.HTML5(response.body)
      links = document.css(".d-header .directory-header-actions a").map { |link| link["href"] }
      expect(links).to eq(%w[/directory/manage /admin])
      expect(document.at_css(".directory-hero a")).to be_nil
      expect(document.at_css(".d-header .login-button")).to be_nil
    end
  end

  it "links moderators to directory management without offering administrator access" do
    sign_in(moderator)
    get "/directory"

    expect(response.status).to eq(200)
    links =
      Nokogiri.HTML5(response.body).css(".directory-header-actions a").map { |link| link["href"] }
    expect(links).to eq(["/directory/manage"])
  end

  it "preserves a configured URL prefix in staff navigation" do
    sign_in(admin)
    set_subfolder("/community")
    get "/directory"

    links =
      Nokogiri.HTML5(response.body).css(".directory-header-actions a").map { |link| link["href"] }
    expect(links).to eq(%w[/community/directory/manage /community/admin])
  end
end
