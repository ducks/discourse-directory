# frozen_string_literal: true

RSpec.describe DiscourseDirectory::Geocoder do
  subject(:geocoder) { described_class.new }

  it "returns the first valid Nominatim result" do
    geocoder.stubs(:fetch).returns('[{"lat":"45.5202471","lon":"-122.6741949"}]')

    coordinates = geocoder.coordinates("Portland, Oregon")

    expect(coordinates.latitude).to eq(45.5202471)
    expect(coordinates.longitude).to eq(-122.6741949)
  end

  it "returns no coordinates for an empty or malformed result" do
    expect(geocoder.coordinates("")).to be_nil

    geocoder.stubs(:fetch).returns("[]")
    expect(geocoder.coordinates("Nowhere")).to be_nil

    geocoder.stubs(:fetch).returns('[{"lat":"999","lon":"-122"}]')
    expect(geocoder.coordinates("Invalid")).to be_nil
  end
end
