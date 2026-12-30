require "sidekiq/web"

Rails.application.routes.draw do
  sidekiq_authenticated = lambda do |request|
    user_id = request.session[:user_id] || request.session["user_id"]
    user_id.present? && User.admins.exists?(id: user_id)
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


  # Photos and voice notes from chats, for both dashboards.
  get "chat_media/:id", to: "chat_media#show", as: :chat_media

  namespace :oauth do
    get "meta/start", to: "meta#start", as: :meta_start
    get "meta/callback", to: "meta#callback", as: :meta_callback
  end

  get "webhooks/meta/instagram", to: "instagram/webhook#verify"
  post "webhooks/meta/instagram", to: "instagram/webhook#receive"


  # The business's own pages: a stripped-down dashboard for its owner login.
  scope module: :consumer do
    root "home#index"
    resources :leads, only: %i[index show] do
      post :close, on: :member
      post :reopen, on: :member
      resources :items, only: %i[edit update] do
        patch :mark_ordered, on: :member
      end
    end
    resources :customers, only: %i[index show edit update]
    resources :conversations, only: %i[index show] do
      patch :take_over, on: :member
      patch :hand_back, on: :member
      post :end_visit, on: :member
      patch :mark_personal, on: :member
      patch :mark_test, on: :member
      patch :mark_customer, on: :member
      patch :update_summary, on: :member
    end
    resource :knowledge, only: :show, controller: :knowledge
    resources :knowledge_entries, path: "knowledge/:kind", only: %i[new create edit update destroy], constraints: { kind: /faqs|policies/ }
    resources :quick_replies, except: %i[show] do
      post :toggle_all, on: :collection
    end
  end

  # Everything the people running the app use. The business's own pages are outside it.
  namespace :admin do
    root "dashboard#index"
    get "permission-usage", to: "permission_usage#index"
    resources :leads do
      post :close, on: :member
      post :reopen, on: :member
      resources :customer_items, path: "items", except: %i[index show] do
        patch :mark_ordered, on: :member
      end
    end
    resources :customers, only: %i[index show edit update destroy]
    resource :instagram_settings, only: %i[show update destroy]
    resources :instagram_conversations, only: %i[index show] do
      post :reset, on: :member
      patch :update_status, on: :member
      patch :activate_handoff, on: :member
      patch :resolve_handoff, on: :member
      patch :update_contact, on: :member
      patch :update_summary, on: :member
    end
    resources :instagram_comments, only: %i[index show]
    resources :incoming_webhooks, only: %i[index show]
    resources :handoffs, only: %i[index show]
    resources :users, except: %i[show]

    namespace :config do
      resource :business_content, only: %i[show edit update]
      resources :quick_replies, except: %i[show] do
        post :toggle_all, on: :collection
      end

      resource :dm_settings, only: %i[edit update]
    end
  end

  constraints(sidekiq_authenticated) do
    mount Sidekiq::Web => "/sidekiq"
  end

  get "/sidekiq", to: redirect("/login")
  get "/sidekiq/*path", to: redirect("/login")
end
