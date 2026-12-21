# frozen_string_literal: true

class AddPronounsToDiscourseDirectory < ActiveRecord::Migration[8.0]
  def change
    add_column :discourse_directory_entries, :pronouns, :string, null: false, default: ""
    add_column :discourse_directory_join_requests, :pronouns, :string, null: false, default: ""
  end
end
