# frozen_string_literal: true

module DiscourseDirectory
  class Neighborhood < ActiveRecord::Base
    self.table_name = "discourse_directory_neighborhoods"

    has_many :entries, dependent: :restrict_with_error
    has_many :shops, dependent: :restrict_with_error
    belongs_to :district, optional: true

    validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 100 }
    validates :slug, presence: true, uniqueness: true

    before_validation :set_slug

    scope :ordered, -> { order(:name, :id) }

    private

    def set_slug
      self.slug = Slug.for(name) if name.present?
    end
  end
end

# == Schema Information
#
# Table name: discourse_directory_neighborhoods
#
#  id          :bigint           not null, primary key
#  name        :string           not null
#  slug        :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  district_id :bigint
#
# Indexes
#
#  directory_neighborhoods_lower_name                      (lower((name)::text)) UNIQUE
#  index_discourse_directory_neighborhoods_on_district_id  (district_id)
#  index_discourse_directory_neighborhoods_on_slug         (slug) UNIQUE
#
# Foreign Keys
#
#  directory_neighborhoods_district_fk  (district_id => discourse_directory_districts.id) ON DELETE => nullify
#
