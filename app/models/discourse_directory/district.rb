# frozen_string_literal: true

module DiscourseDirectory
  # A city's coarse division, such as Portland's quadrants. Addresses carry
  # it as a prefix ("1234 SE Division St"), so a shop's district comes from
  # its address; neighborhoods only reference one to group the filter list.
  class District < ActiveRecord::Base
    self.table_name = "discourse_directory_districts"

    has_many :neighborhoods, dependent: :nullify
    has_many :shops, dependent: :nullify

    validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 100 }
    validates :slug, presence: true, uniqueness: true
    validates :prefix,
              length: {
                maximum: 10,
              },
              format: {
                with: /\A[A-Za-z]*\z/,
              },
              uniqueness: {
                case_sensitive: false,
              },
              allow_blank: true

    before_validation :set_slug
    before_validation { self.prefix = prefix.to_s.strip.delete(".").upcase }
    after_commit :assign_shops, if: -> { saved_change_to_prefix? }

    scope :ordered, -> { order(:sort_order, :name, :id) }

    # The district whose prefix is the first matching word of the address:
    # "1234 SE Division St" is SE, "1234 N Example Ave" is N. Dots are
    # ignored ("S.E."). Nil when no word matches.
    def self.for_address(address, districts: where.not(prefix: "").to_a)
      return if address.blank? || districts.empty?

      by_prefix = districts.index_by(&:prefix)
      address
        .delete(".")
        .upcase
        .scan(/[A-Z]+/)
        .each do |word|
          district = by_prefix[word]
          return district if district
        end
      nil
    end

    private

    def set_slug
      self.slug = Slug.for(name) if name.present?
    end

    # A new or changed prefix can claim shops saved before it existed. Shops
    # whose address names no district keep what staff picked.
    def assign_shops
      districts = District.where.not(prefix: "").to_a
      Shop
        .where.not(address: "")
        .find_each do |shop|
          district = District.for_address(shop.address, districts:)
          if district && shop.district_id != district.id
            shop.update_column(:district_id, district.id)
          end
        end
    end
  end
end

# == Schema Information
#
# Table name: discourse_directory_districts
#
#  id         :bigint           not null, primary key
#  name       :string           not null
#  prefix     :string           default(""), not null
#  slug       :string           not null
#  sort_order :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  directory_districts_lower_name               (lower((name)::text)) UNIQUE
#  directory_districts_upper_prefix             (upper((prefix)::text)) UNIQUE WHERE ((prefix)::text <> ''::text)
#  index_discourse_directory_districts_on_slug  (slug) UNIQUE
#
