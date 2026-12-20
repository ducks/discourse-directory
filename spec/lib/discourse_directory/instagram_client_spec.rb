# frozen_string_literal: true

RSpec.describe DiscourseDirectory::InstagramClient do
  subject(:client) { described_class.new }

  let(:handle) { "heart_eyes_tattoo" }

  # Synthetic pages shaped like Instagram's: the JSON its app embeds, and the
  # link-preview tags. Not captured from instagram.com.
  let(:json_page) { <<~HTML }
      <script>{"username":"heart_eyes_tattoo","profile_pic_url":"https:\\/\\/cdn.example.com\\/profile.jpg?x=1\\u002526y=2","biography":"Tattoo shop\\nPortland \\u2764\\ufe0f","full_name":"Heart Eyes Tattoo"}</script>
    HTML
  let(:meta_page) { <<~HTML }
      <html><head>
        <meta property="og:url" content="https://www.instagram.com/heart_eyes_tattoo/">
        <meta property="og:title" content="Heart Eyes Tattoo (@heart_eyes_tattoo) &#x2022; Instagram photos and videos">
        <meta property="og:image" content="https://cdn.example.com/og.jpg">
      </head></html>
    HTML

  def stub_profile(path = "/#{handle}/")
    stub_request(:get, %r{\Ahttps://(www\.instagram\.com|1\.2\.3\.4)#{Regexp.escape(path)}\z})
  end

  it "identifies as this Discourse server, not a search engine" do
    request = stub_profile.with(headers: { "User-Agent" => Discourse.user_agent })
    request.to_return(status: 200, body: json_page)

    client.profile(handle)

    expect(request).to have_been_requested
  end

  it "reads the profile from Instagram's embedded JSON" do
    stub_profile.to_return(status: 200, body: json_page)

    profile = client.profile(handle)

    expect(profile.name).to eq("Heart Eyes Tattoo")
    expect(profile.bio).to eq("Tattoo shop\nPortland ❤️")
    expect(profile.image_url).to eq("https://cdn.example.com/profile.jpg?x=1%26y=2")
  end

  it "falls back to link-preview tags, which carry no biography" do
    stub_profile.to_return(status: 200, body: meta_page)

    profile = client.profile(handle)

    expect(profile.name).to eq("Heart Eyes Tattoo")
    expect(profile.bio).to be_nil
    expect(profile.image_url).to eq("https://cdn.example.com/og.jpg")
  end

  it "rejects a page for a different profile" do
    stub_profile.to_return(status: 200, body: '{"username":"someone_else"}')

    expect { client.profile(handle) }.to raise_error(described_class::NotFound)
  end

  it "reports a missing handle as not found" do
    stub_profile.to_return(status: 404, body: "")

    expect { client.profile(handle) }.to raise_error(described_class::NotFound)
  end

  [401, 403, 429].each do |status|
    it "reports HTTP #{status} as Instagram refusing this server" do
      stub_profile.to_return(status:, body: "")

      expect { client.profile(handle) }.to raise_error(described_class::Blocked, /#{status}/)
    end
  end

  it "reports a redirect to the login page as a refusal" do
    stub_profile.to_return(
      status: 302,
      headers: {
        "Location" => "https://www.instagram.com/accounts/login/?next=/#{handle}/",
      },
    )
    stub_profile("/accounts/login/?next=/#{handle}/").to_return(status: 200, body: "<form>")

    expect { client.profile(handle) }.to raise_error(described_class::Blocked, /login/)
  end

  it "reports a login form served in place of the profile as a refusal" do
    stub_profile.to_return(status: 200, body: '<a href="/accounts/login/">Log in</a>')

    expect { client.profile(handle) }.to raise_error(described_class::Blocked)
  end

  it "reports a page without the profile as unreadable" do
    stub_profile.to_return(status: 200, body: "<html><body>Something else</body></html>")

    expect { client.profile(handle) }.to raise_error(described_class::Unreadable)
  end
end
