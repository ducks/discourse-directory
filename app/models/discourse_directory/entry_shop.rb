# frozen_string_literal: true

module DiscourseDirectory
  class EntryShop < ActiveRecord::Base
    self.table_name = "discourse_directory_entry_shops"

    belongs_to :entry
    belongs_to :shop

    validates :entry_id, uniqueness: { scope: :shop_id }
  end
end
