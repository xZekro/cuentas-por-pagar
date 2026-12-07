Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    resource :session, only: %i[create destroy]
    resource :me, only: :show, controller: "me"
    resources :suppliers, only: %i[index create]
    resources :payable_invoices, only: %i[index create] do
      post :import, on: :collection
      post :resolve_duplicate, on: :member
    end
    resources :payment_batches, only: %i[index show create] do
      member do
        post :approve
        post :mark_paid
        post :cancel
        get :export
      end
    end
    resources :audit_events, only: :index
  end
end
