# frozen_string_literal: true

module DiscourseDirectory
  class Specialization < ActiveRecord::Base
    self.table_name = "discourse_directory_specializations"

    has_many :entry_specializations, dependent: :restrict_with_error
    has_many :entries, through: :entry_specializations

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
