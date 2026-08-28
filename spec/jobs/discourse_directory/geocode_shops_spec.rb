# frozen_string_literal: true

RSpec.describe Jobs::DiscourseDirectory::GeocodeShop do
  before { SiteSetting.discourse_directory_enabled = true }

  it "stores coordinates when the queued address is still current" do
    shop = DiscourseDirectory::Shop.create!(name: "Heart Eyes", address: "5280 SE Foster Rd")
    coordinates =
      DiscourseDirectory::Geocoder::Coordinates.new(latitude: 45.482, longitude: -122.608)
    DiscourseDirectory::Geocoder
      .any_instance
      .stubs(:coordinates)
      .with(shop.address)
      .returns(coordinates)

    described_class.new.execute(shop_id: shop.id, address: shop.address)

    expect(shop.reload).to have_attributes(latitude: 45.482, longitude: -122.608)
  end

  it "does not apply stale coordinates after an address changes" do
    shop = DiscourseDirectory::Shop.create!(name: "Heart Eyes", address: "Old address")
    shop.update!(address: "New address")
    DiscourseDirectory::Geocoder.any_instance.expects(:coordinates).never

    described_class.new.execute(shop_id: shop.id, address: "Old address")

    expect(shop.reload.latitude).to be_nil
  end
end

RSpec.describe Jobs::DiscourseDirectory::GeocodeShops do
  before { SiteSetting.discourse_directory_enabled = true }

  it "stagger-enqueues active shops that still need coordinates" do
    missing = DiscourseDirectory::Shop.create!(name: "Missing", address: "1 Main St")
    DiscourseDirectory::Shop.create!(
      name: "Located",
      address: "2 Main St",
      latitude: 45.5,
      longitude: -122.6,
    )
    DiscourseDirectory::Shop.create!(name: "Inactive", address: "3 Main St", active: false)

    Sidekiq::Testing.fake! do
      Jobs.run_later!
      jobs = Jobs::DiscourseDirectory::GeocodeShop.jobs
      jobs.clear

      described_class.new.execute

      expect(jobs.map { |job| job.dig("args", 0, "shop_id") }).to eq([missing.id])
    end
  end
end
