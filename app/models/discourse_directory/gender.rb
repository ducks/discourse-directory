# frozen_string_literal: true

module DiscourseDirectory
  # Staff-curated, so the directory owner picks the wording. People choose
  # their own on the join form; a person with none is simply not shown under
  # any.
  class Gender < ActiveRecord::Base
    self.table_name = "discourse_directory_genders"

    has_many :entry_genders, dependent: :restrict_with_error
    has_many :entries, through: :entry_genders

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
# Table name: discourse_directory_genders
#
#  id         :bigint           not null, primary key
#  name       :string           not null
#  slug       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  directory_genders_lower_name               (lower((name)::text)) UNIQUE
#  index_discourse_directory_genders_on_slug  (slug) UNIQUE
#
