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

  namespace :config do
    resource :business_content, only: %i[show edit update]
    resources :checkpoint_flows, only: %i[index new create edit update] do
      post :activate, on: :member
    end
    resources :knowledge_chunks, only: %i[index] do
      post :rebuild, on: :collection
    end
    get :effective, to: "effective_configs#show"

    resources :prompt_profiles, only: %i[index new create edit update] do
      post :activate, on: :member
    end
    resources :conversation_policies, only: %i[index new create edit update] do
      post :activate, on: :member
    end
    resources :messaging_policies, only: %i[index new create edit update] do
      post :activate, on: :member
    end
  end

  namespace :api, defaults: { format: :json } do
    resources :instagram_contacts, only: %i[index show create]

    namespace :config do
      resources :prompt_profiles, only: %i[index create update] do
        post :activate, on: :member
      end
      resources :conversation_policies, only: %i[index create update] do
        post :activate, on: :member
      end
      resources :messaging_policies, only: %i[index create update] do
        post :activate, on: :member
      end
      get :effective, to: "effective#show"
    end
  end

  mount Sidekiq::Web => "/sidekiq"
end
