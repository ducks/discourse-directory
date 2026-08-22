# frozen_string_literal: true

module DiscourseDirectory
  class Neighborhood < ActiveRecord::Base
    self.table_name = "discourse_directory_neighborhoods"

    has_many :entries, dependent: :nullify
    has_many :shops, dependent: :nullify

    validates :name,
              presence: true,
              uniqueness: {
                case_sensitive: false
              },
              length: {
                maximum: 100
              }
    validates :slug, presence: true, uniqueness: true

    before_validation :set_slug

    scope :ordered, -> { order(:name, :id) }

    private

    def set_slug
      self.slug = Slug.for(name) if name.present?
    end
  end
end
