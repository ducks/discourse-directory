# frozen_string_literal: true

RSpec.describe DiscourseDirectory::InstagramClient do
  subject(:client) { described_class.new }

  it "extracts public profile metadata from Instagram's embedded JSON" do
    html = <<~HTML
      <script>{"username":"heart_eyes_tattoo","profile_pic_url":"https:\\/\\/cdn.example.com\\/profile.jpg?x=1\\u002526y=2","biography":"Tattoo shop\\nPortland \\u2764\\ufe0f","full_name":"Heart Eyes Tattoo"}</script>
    HTML
    client.stubs(:fetch_profile_html).returns(html)

    profile = client.profile("heart_eyes_tattoo")

    expect(profile.name).to eq("Heart Eyes Tattoo")
    expect(profile.bio).to eq("Tattoo shop\nPortland ❤️")
    expect(profile.image_url).to eq(
      "https://cdn.example.com/profile.jpg?x=1%26y=2"
    )
  end

  it "rejects a response for a different profile" do
    client.stubs(:fetch_profile_html).returns('{"username":"someone_else"}')

    expect { client.profile("heart_eyes_tattoo") }.to raise_error(
      RuntimeError,
      /requested public profile/
    )
  end
end
