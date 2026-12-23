Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "applications#index"

  resources :applications, param: :slug do
    resources :users, except: %i[index show]
  end
  resources :certificates, only: %i[index new create show destroy] do
    collection do
      get :new_generated
      post :generate
    end
  end

  # What an SP talks to
  match "apps/:slug/sso", to: "sso#show", via: %i[get post], as: :sso
  get "apps/:slug/idp-init", to: "sso#show", defaults: { idp_initiated: true }, as: :idp_init
  post "apps/:slug/sso/response", to: "sso#create", as: :sso_response
  get "apps/:slug/metadata", to: "metadata#show", as: :metadata, defaults: { format: :xml }
end
