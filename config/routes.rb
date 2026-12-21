# frozen_string_literal: true

DiscourseDirectory::Engine.routes.draw do
  root to: "directory#index"
  get "removal" => "directory#removal", :as => :removal
  get "join" => "directory#join", :as => :join
  post "join" => "directory#create_join_request"
  get "sitemap.xml" => "directory#sitemap", :defaults => { format: :xml }
  get "people/:id(/:slug)" => "directory#person", :as => :person
  get "shops/:id(/:slug)" => "directory#shop", :as => :shop

  get "manage" => "admin#index"
  get "manage/people/new" => "admin#new_entry"
  post "manage/people" => "admin#create_entry"
  get "manage/people/:id/edit" => "admin#edit_entry"
  get "manage/people/:id/delete" => "admin#delete_entry"
  post "manage/people/:id" => "admin#update_entry"
  post "manage/people/:id/sync-instagram" => "admin#sync_entry_instagram"
  delete "manage/people/:id" => "admin#destroy_entry"

  get "manage/shops/new" => "admin#new_shop"
  post "manage/shops" => "admin#create_shop"
  get "manage/shops/:id/edit" => "admin#edit_shop"
  get "manage/shops/:id/delete" => "admin#delete_shop"
  post "manage/shops/:id" => "admin#update_shop"
  post "manage/shops/:id/sync-instagram" => "admin#sync_shop_instagram"
  delete "manage/shops/:id" => "admin#destroy_shop"

  post "manage/join-requests/:id/approve" => "admin#approve_join_request"
  delete "manage/join-requests/:id" => "admin#reject_join_request"

  post "manage/districts" => "admin#create_district"
  delete "manage/districts/:id" => "admin#destroy_district"
  post "manage/neighborhoods" => "admin#create_neighborhood"
  post "manage/neighborhoods/:id" => "admin#update_neighborhood"
  delete "manage/neighborhoods/:id" => "admin#destroy_neighborhood"
  post "manage/specializations" => "admin#create_specialization"
  delete "manage/specializations/:id" => "admin#destroy_specialization"
  post "manage/genders" => "admin#create_gender"
  delete "manage/genders/:id" => "admin#destroy_gender"
end

Discourse::Application.routes.draw { mount ::DiscourseDirectory::Engine, at: "/directory" }
