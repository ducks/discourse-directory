# frozen_string_literal: true

RSpec.describe DiscourseDirectory::Entry do
  it "stores people, shops, specialisations, and their many-to-many relationships" do
    neighborhood = DiscourseDirectory::Neighborhood.create!(name: "Mississippi")
    specialization =
      DiscourseDirectory::Specialization.create!(name: "Fine line")
    shop =
      DiscourseDirectory::Shop.create!(
        name: "Rose City Tattoo",
        neighborhood:,
        bio_raw: "A **welcoming** studio."
      )
    entry =
      DiscourseDirectory::Entry.create!(
        name: "River Stone",
        bio_raw: "Botanical **tattooing**.",
        shops: [shop],
        specializations: [specialization]
      )

    expect(entry.shops).to contain_exactly(shop)
    expect(entry.specializations).to contain_exactly(specialization)
    expect(entry.all_neighborhoods).to contain_exactly(neighborhood)
    expect(entry.bio_cooked).to include("<strong>tattooing</strong>")
    expect(shop.bio_cooked).to include("<strong>welcoming</strong>")
  end

  it "normalizes Instagram handles and validates public URLs" do
    entry =
      DiscourseDirectory::Entry.new(
        name: "River Stone",
        instagram_handle: " @river.stone ",
        booking_url: "javascript:alert(1)"
      )
    shop =
      DiscourseDirectory::Shop.new(
        name: "Rose City Tattoo",
        website_url: "javascript:alert(1)"
      )

    expect(entry).not_to be_valid
    expect(entry.instagram_handle).to eq("river.stone")
    expect(entry.errors[:booking_url]).to be_present
    expect(shop).not_to be_valid
    expect(shop.errors[:website_url]).to be_present
  end

  it "generates stable taxonomy slugs without prefixes" do
    neighborhood = DiscourseDirectory::Neighborhood.create!(name: "Mississippi")
    specialization =
      DiscourseDirectory::Specialization.create!(name: "Fine Line")

    expect(neighborhood.slug).to eq("mississippi")
    expect(specialization.slug).to eq("fine-line")
  end
end
