# frozen_string_literal: true

module DiscourseDirectory
  class EntryShop < ActiveRecord::Base
    self.table_name = "discourse_directory_entry_shops"

    belongs_to :entry
    belongs_to :shop

    validates :entry_id, uniqueness: { scope: :shop_id }
  end
end

# == Schema Information
#
# Table name: discourse_directory_entry_shops
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  entry_id   :bigint           not null
#  shop_id    :bigint           not null
#
# Indexes
#
#  directory_entry_shops_entry_shop  (entry_id,shop_id) UNIQUE
#  directory_entry_shops_shop_entry  (shop_id,entry_id)
#
# Foreign Keys
#
#  directory_entry_shops_entry_fk  (entry_id => discourse_directory_entries.id) ON DELETE => cascade
#  directory_entry_shops_shop_fk   (shop_id => discourse_directory_shops.id) ON DELETE => cascade
#
