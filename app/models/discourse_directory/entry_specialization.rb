# frozen_string_literal: true

module DiscourseDirectory
  class EntrySpecialization < ActiveRecord::Base
    self.table_name = "discourse_directory_entry_specializations"

    belongs_to :entry
    belongs_to :specialization

    validates :entry_id, uniqueness: { scope: :specialization_id }
  end
end
