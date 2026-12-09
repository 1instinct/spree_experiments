Spree::Core::Engine.add_routes do
  namespace :api, defaults: { format: 'json' } do
    namespace :v2 do
      namespace :experiments do
        resources :assignments, only: :index
        resource :identify, only: :create, controller: :identify
        resources :events, only: :create
      end
    end
  end
end
