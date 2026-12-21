# frozen_string_literal: true

RSpec.describe DiscourseDirectory::District do
  let!(:se) { described_class.create!(name: "Southeast", prefix: "se") }
  let!(:ne) { described_class.create!(name: "Northeast", prefix: "NE") }
  let!(:north) { described_class.create!(name: "North", prefix: "N") }

  it "normalizes the prefix and slugs the name" do
    expect(se).to have_attributes(prefix: "SE", slug: "southeast")
    expect(described_class.new(name: "Southwest", prefix: "S.W.").tap(&:valid?).prefix).to eq("SW")
    expect(described_class.new(name: "Elsewhere", prefix: "NE")).not_to be_valid
    expect(described_class.new(name: "Elsewhere", prefix: "N 1")).not_to be_valid
    expect(described_class.new(name: "Unprefixed")).to be_valid
  end

  it "finds the district named by the first matching word of an address" do
    expect(described_class.for_address("1234 SE Division St, Portland, OR")).to eq(se)
    expect(described_class.for_address("1234 S.E. Division St")).to eq(se)
    expect(described_class.for_address("1234 N Mississippi Ave")).to eq(north)
    expect(described_class.for_address("1234 NE Alberta St")).to eq(ne)
    expect(described_class.for_address("1234 E Burnside St")).to be_nil
    expect(described_class.for_address("Senate Building")).to be_nil
    expect(described_class.for_address("")).to be_nil
  end

  it "sets a shop's district from its address and keeps it when the address names none" do
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", address: "1 SE Stark St")
    expect(shop.district).to eq(se)

    shop.update!(address: "1 NE Glisan St")
    expect(shop.reload.district).to eq(ne)

    shop.update!(address: "1 E Burnside St")
    expect(shop.reload.district).to eq(ne)

    shop.update!(district: nil)
    expect(shop.reload.district).to be_nil
  end

  it "keeps a district staff pick unless the address changes" do
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", address: "1 E Burnside St")
    shop.update!(district: ne)
    shop.update!(name: "Rose City Tattoo Co")
    expect(shop.reload.district).to eq(ne)

    shop.update!(address: "2 E Burnside St", district: se)
    expect(shop.reload.district).to eq(se)
  end

  it "claims existing shops when a prefix is added" do
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", address: "1 SW Oak St")
    expect(shop.district).to be_nil

    sw = described_class.create!(name: "Southwest", prefix: "SW")
    expect(shop.reload.district).to eq(sw)
  end

  it "falls back to the neighborhood's district" do
    neighborhood = DiscourseDirectory::Neighborhood.create!(name: "Montavilla", district: se)
    plain = DiscourseDirectory::Shop.create!(name: "Plain", address: "1 Main St", neighborhood:)
    prefixed =
      DiscourseDirectory::Shop.create!(name: "Prefixed", address: "1 NE Glisan St", neighborhood:)

    expect(plain.place_district).to eq(se)
    expect(prefixed.place_district).to eq(ne)
    expect(DiscourseDirectory::Shop.new(name: "Nowhere").place_district).to be_nil
  end

  it "releases neighborhoods and shops when removed" do
    neighborhood = DiscourseDirectory::Neighborhood.create!(name: "Sellwood", district: se)
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", address: "1 SE Stark St")

    se.destroy!

    expect(neighborhood.reload.district).to be_nil
    expect(shop.reload.district).to be_nil
  end
end
