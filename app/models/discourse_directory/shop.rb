# frozen_string_literal: true

module DiscourseDirectory
  class Shop < ActiveRecord::Base
    self.table_name = "discourse_directory_shops"

    include InstagramSyncable

    belongs_to :neighborhood, optional: true
    has_many :entry_shops, dependent: :destroy
    has_many :entries, through: :entry_shops

    validates :name, presence: true, length: { maximum: 200 }
    validates :address, length: { maximum: 500 }
    validates :website_url,
              length: {
                maximum: 2_000
              },
              url: true,
              allow_blank: true

    before_save :cook_bio, if: :will_save_change_to_bio_raw?

    scope :active, -> { where(active: true) }
    scope :ordered, -> { order(:sort_order, :name, :id) }

    def slug
      Slug.for(name)
    end

    private

    def cook_bio
      self.bio_cooked = PrettyText.cook(bio_raw)
    end
  end
end
