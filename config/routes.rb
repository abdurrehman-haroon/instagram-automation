require "sidekiq/web"

Rails.application.routes.draw do
  sidekiq_authenticated = lambda do |request|
    account_id = request.session[:instagram_account_id] || request.session["instagram_account_id"]
    account_id.present? && InstagramAccount.exists?(id: account_id)
  end

  get "up" => "rails/health#show", as: :rails_health_check

  get "login", to: "sessions#new"
  post "login", to: "sessions#create"
  delete "logout", to: "sessions#destroy"
  resource :setup, only: %i[new create], controller: :setup
  get "privacy", to: "legal#privacy"
  get "terms", to: "legal#terms"
  get "data-deletion", to: "legal#data_deletion"
  post "meta/data_deletion", to: "meta/data_deletion#create"
  get "permission-usage", to: "permission_usage#index"

  root "dashboard#index"
  resources :leads, only: %i[index]

  namespace :oauth do
    get "meta/start", to: "meta#start", as: :meta_start
    get "meta/callback", to: "meta#callback", as: :meta_callback
  end

  get "webhooks/meta/instagram", to: "instagram/webhook#verify"
  post "webhooks/meta/instagram", to: "instagram/webhook#receive"

  resource :instagram_settings, only: %i[show update destroy]
  resources :instagram_conversations, only: %i[index show] do
    post :reset, on: :member
    patch :update_status, on: :member
    patch :activate_handoff, on: :member
    patch :resolve_handoff, on: :member
    patch :update_contact, on: :member
  end
  resources :instagram_comments, only: %i[index show]
  resources :incoming_webhooks, only: %i[index show]
  resources :handoffs, only: %i[index show]

  namespace :config do
    resource :business_content, only: %i[show edit update]
    resources :quick_replies, except: %i[show] do
      post :toggle_all, on: :collection
    end

    resources :prompt_profiles, only: %i[index new create edit update] do
      post :activate, on: :member
      post :duplicate, on: :member
    end
    resources :messaging_policies, only: %i[index new create edit update] do
      post :activate, on: :member
      post :duplicate, on: :member
    end
  end

  constraints(sidekiq_authenticated) do
    mount Sidekiq::Web => "/sidekiq"
  end

  get "/sidekiq", to: redirect("/login")
  get "/sidekiq/*path", to: redirect("/login")
end
