# frozen_string_literal: true

RSpec.describe DiscourseDirectory::Entry do
  fab!(:image_upload)

  it "stores people, shops, specializations, and their many-to-many relationships" do
    neighborhood = DiscourseDirectory::Neighborhood.create!(name: "Mississippi")
    specialization = DiscourseDirectory::Specialization.create!(name: "Fine line")
    shop =
      DiscourseDirectory::Shop.create!(
        name: "Rose City Tattoo",
        neighborhood:,
        bio_raw: "A **welcoming** studio.",
      )
    entry =
      DiscourseDirectory::Entry.create!(
        name: "River Stone",
        bio_raw: "Botanical **tattooing**.",
        shops: [shop],
        specializations: [specialization],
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
        booking_url: "javascript:alert(1)",
      )
    shop =
      DiscourseDirectory::Shop.new(
        name: "Rose City Tattoo",
        instagram_handle: " @rose.city ",
        website_url: "javascript:alert(1)",
      )

    expect(entry).not_to be_valid
    expect(entry.instagram_handle).to eq("river.stone")
    expect(entry.errors[:booking_url]).to be_present
    expect(shop).not_to be_valid
    expect(shop.instagram_handle).to eq("rose.city")
    expect(shop.errors[:website_url]).to be_present
  end

  it "generates stable taxonomy slugs without prefixes" do
    neighborhood = DiscourseDirectory::Neighborhood.create!(name: "Mississippi")
    specialization = DiscourseDirectory::Specialization.create!(name: "Fine Line")

    expect(neighborhood.slug).to eq("mississippi")
    expect(specialization.slug).to eq("fine-line")
  end

  it "keeps its image alive through a Discourse upload reference" do
    entry = DiscourseDirectory::Entry.create!(name: "River Stone", image_upload:)

    expect(entry.image_upload).to eq(image_upload)
    expect(UploadReference.exists?(upload: image_upload, target: entry)).to eq(true)

    entry.update!(image_upload: nil)
    expect(UploadReference.exists?(upload: image_upload, target: entry)).to eq(false)
  end

  it "registers directory images as public on a login-required site" do
    SiteSetting.stubs(:secure_uploads?).returns(true)
    SiteSetting.stubs(:login_required?).returns(true)
    SiteSetting.stubs(:secure_uploads_pm_only?).returns(false)

    security = UploadSecurity.new(Upload.new, type: "discourse_directory", creating: true)

    expect(security.should_be_secure?).to eq(false)
  end

  it "clears stale shop coordinates when its address changes" do
    shop =
      DiscourseDirectory::Shop.create!(
        name: "Heart Eyes",
        address: "1 Main St",
        latitude: 45.5,
        longitude: -122.6,
      )

    shop.update!(address: "2 Main St")

    expect(shop).to have_attributes(latitude: nil, longitude: nil)
  end
end
