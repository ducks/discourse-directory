# frozen_string_literal: true

# Idempotent demo data for local development and automated screenshots.
SiteSetting.discourse_directory_enabled = true
SiteSetting.discourse_directory_title = "Portland Tattoo Directory"
SiteSetting.discourse_directory_description =
  "Find local tattooers, their specialties, and the shops where they work."
SiteSetting.discourse_directory_entry_singular = "tattooer"
SiteSetting.discourse_directory_entry_plural = "tattooers"

module DiscourseDirectoryScreenshotSeed
  module_function

  def upsert(model, name, attributes = {})
    record = model.find_or_initialize_by(name: name)
    record.update!(attributes)
    record
  end
end

include DiscourseDirectoryScreenshotSeed

neighborhoods =
  ["Alberta Arts District", "Foster-Powell", "Mississippi"].to_h do |name|
    [name, upsert(DiscourseDirectory::Neighborhood, name)]
  end

specializations =
  ["Blackwork", "Botanical", "Fine line", "Traditional"].to_h do |name|
    [name, upsert(DiscourseDirectory::Specialization, name)]
  end

shops =
  {
    "Heart Eyes Tattoo" => {
      neighborhood: neighborhoods.fetch("Foster-Powell"),
      address: "5280 SE Foster Rd, Portland, OR 97206",
      bio_raw: "A welcoming neighborhood tattoo studio in Southeast Portland.",
      instagram_handle: "heart_eyes_tattoo",
      active: true,
    },
    "Rose City Tattoo" => {
      neighborhood: neighborhoods.fetch("Alberta Arts District"),
      address: "2200 NE Alberta St, Portland, OR 97211",
      bio_raw: "Custom tattooing in the heart of the Alberta Arts District.",
      website_url: "https://example.com/rose-city-tattoo",
      active: true,
    },
  }.to_h { |name, attributes| [name, upsert(DiscourseDirectory::Shop, name, attributes)] }

people = {
  "Dani Flores" => {
    bio_raw: "Fine-line florals and delicate botanical work.",
    instagram_handle: "dani.flores.tattoo",
    shops: [shops.fetch("Heart Eyes Tattoo")],
    specializations: [specializations.fetch("Botanical"), specializations.fetch("Fine line")],
  },
  "Jamie Park" => {
    bio_raw: "Bold traditional work with a playful Pacific Northwest influence.",
    shops: [shops.fetch("Heart Eyes Tattoo"), shops.fetch("Rose City Tattoo")],
    specializations: [specializations.fetch("Traditional")],
  },
  "Morgan Reed" => {
    bio_raw: "Blackwork, geometric forms, and large-scale custom pieces.",
    shops: [shops.fetch("Rose City Tattoo")],
    specializations: [specializations.fetch("Blackwork")],
  },
  "Riley Chen" => {
    bio_raw: "Small color pieces and nature-inspired flash.",
    neighborhood: neighborhoods.fetch("Mississippi"),
    booking_url: "https://example.com/riley/book",
    shops: [],
    specializations: [specializations.fetch("Botanical"), specializations.fetch("Traditional")],
  },
}

people.each do |name, attributes|
  shops_for_entry = attributes.delete(:shops)
  specializations_for_entry = attributes.delete(:specializations)
  entry = upsert(DiscourseDirectory::Entry, name, attributes.merge(active: true))
  entry.shops = shops_for_entry
  entry.specializations = specializations_for_entry
end
