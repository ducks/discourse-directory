# frozen_string_literal: true

module DiscourseDirectory
  class EntryGender < ActiveRecord::Base
    self.table_name = "discourse_directory_entry_genders"

    belongs_to :entry
    belongs_to :gender

    validates :entry_id, uniqueness: { scope: :gender_id }
  end
end

# == Schema Information
#
# Table name: discourse_directory_entry_genders
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  entry_id   :bigint           not null
#  gender_id  :bigint           not null
#
# Indexes
#
#  directory_entry_genders_entry_gender  (entry_id,gender_id) UNIQUE
#  directory_entry_genders_gender_entry  (gender_id,entry_id)
#
# Foreign Keys
#
#  directory_entry_genders_entry_fk   (entry_id => discourse_directory_entries.id) ON DELETE => cascade
#  directory_entry_genders_gender_fk  (gender_id => discourse_directory_genders.id) ON DELETE => cascade
#
