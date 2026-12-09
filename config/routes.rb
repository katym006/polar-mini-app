Rails.application.routes.draw do
  devise_for :users, controllers: { registrations: "users/registrations" }
  resource :account, only: :show
  resource :registration_verification, only: %i[show create]

  namespace :admin do
    root to: "dashboard#show"
  end

  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resources :mood_entries, only: %i[index create]
    end
  end

  resources :mood_entries
  resources :articles
  resources :screening_tests do
    member do
      get :take
      post :complete
    end
  end
  resources :specialists
  resources :newsletter_subscriptions, only: :create
  get "about", to: "home#about", as: :about
  root "home#index"
end
