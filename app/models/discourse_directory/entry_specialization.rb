# frozen_string_literal: true

module DiscourseDirectory
  class EntrySpecialization < ActiveRecord::Base
    self.table_name = "discourse_directory_entry_specializations"

    belongs_to :entry
    belongs_to :specialization

    validates :entry_id, uniqueness: { scope: :specialization_id }
  end
end

# == Schema Information
#
# Table name: discourse_directory_entry_specializations
#
#  id                :bigint           not null, primary key
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  entry_id          :bigint           not null
#  specialization_id :bigint           not null
#
# Indexes
#
#  directory_entry_specializations_entry_specialization  (entry_id,specialization_id) UNIQUE
#  directory_entry_specializations_specialization_entry  (specialization_id,entry_id)
#
# Foreign Keys
#
#  directory_entry_specializations_entry_fk           (entry_id => discourse_directory_entries.id) ON DELETE => cascade
#  directory_entry_specializations_specialization_fk  (specialization_id => discourse_directory_specializations.id) ON DELETE => cascade
#
