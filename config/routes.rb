require "sidekiq/web"

Rails.application.routes.draw do
  devise_for :users

  get "up" => "rails/health#show", as: :rails_health_check

  # Common landing page: public introduction, or the module shell once signed in.
  authenticated :user do
    root "dashboard#show", as: :authenticated_root
  end
  root "pages#home"
  get "api-docs" => "pages#api", as: :api_docs

  resource :profile, only: %i[show edit update] do
    post :request_upgrade
    post :api_token, action: :generate_api_token
    delete :api_token, action: :revoke_api_token
  end

  # ---- Forecasting module -------------------------------------------------
  resources :scenarios, path: "plans" do
    member do
      post :archive
      get :copy, action: :new_copy
      post :copy, action: :create_copy
    end

    resources :uploads, only: %i[new create show] do
      post :load, on: :member
    end

    resources :product_groups, path: "groups" do
      patch :seasonality, on: :member
      patch :assign, on: :collection
    end

    resources :products, only: %i[show update] do
      member do
        patch :seasonality
        get :plan
        patch :plan, action: :update_plan
      end
    end

    resources :forecast_runs, path: "runs", only: %i[create show]

    # ---- Reporting & export module ----------------------------------------
    resource :report, only: :show
    get "export/plan", to: "exports#plan", as: :export_plan
    get "export/raw", to: "exports#raw", as: :export_raw
    get "export/forecast", to: "exports#forecast", as: :export_forecast
  end

  get "reporting" => "reports#index", as: :reporting

  # ---- Admin --------------------------------------------------------------
  namespace :admin do
    root "dashboard#show"
    resources :users, only: %i[index show edit update] do
      post :toggle_disabled, on: :member
    end
    resources :units, except: :show
    resource :settings, only: %i[show update]
  end

  authenticate :user, ->(user) { user.admin? } do
    mount Sidekiq::Web => "/admin/sidekiq"
  end

  # ---- ERP API ------------------------------------------------------------
  namespace :api do
    namespace :v1, defaults: { format: :json } do
      get "swagger" => "docs#swagger", defaults: { format: :yaml }
      resources :plans, only: %i[index] do
        get :export, on: :member
      end
      resources :series, only: :create
      resources :forecasts, only: %i[create show]
      resources :products, only: :index
      resources :groups, only: :index
    end
  end

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?
end
