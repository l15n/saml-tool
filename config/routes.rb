Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "applications#index"

  resources :applications, param: :slug do
    resources :users, except: %i[index show]
  end
  # Rotation controls: which certificates are in metadata, and which one signs.
  scope "applications/:application_slug/certificates/:certificate_id", controller: :application_certificates do
    post "publish", action: :publish, as: :publish_application_certificate
    delete "publish", action: :unpublish, as: :unpublish_application_certificate
    post "sign", action: :sign, as: :sign_application_certificate
  end
  resources :certificates, only: %i[index new create show destroy] do
    collection do
      get :new_generated
      post :generate
    end
  end

  resource :bundle, only: :show do
    post :export
    post :import
  end

  # What an SP talks to
  match "apps/:slug/sso", to: "sso#show", via: %i[get post], as: :sso
  get "apps/:slug/idp-init", to: "sso#show", defaults: { idp_initiated: true }, as: :idp_init
  post "apps/:slug/sso/response", to: "sso#create", as: :sso_response
  get "apps/:slug/metadata", to: "metadata#show", as: :metadata, defaults: { format: :xml }
end
