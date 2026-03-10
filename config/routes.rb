require "sidekiq/web"

Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "dashboard#show"

  namespace :oauth do
    get "meta/start", to: "meta#start", as: :meta_start
    get "meta/callback", to: "meta#callback", as: :meta_callback
  end

  get "webhooks/meta/instagram", to: "instagram/webhook#verify"
  post "webhooks/meta/instagram", to: "instagram/webhook#receive"

  resources :instagram_accounts, only: %i[index show]
  resources :instagram_contacts, only: %i[index show]
  resources :instagram_conversations, only: %i[index show]
  resources :instagram_messages, only: %i[index show]
  resources :incoming_webhooks, only: %i[index show]

  namespace :api, defaults: { format: :json } do
    resources :instagram_contacts, only: %i[index show create]
  end

  mount Sidekiq::Web => "/sidekiq"
end
