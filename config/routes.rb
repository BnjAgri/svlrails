Rails.application.routes.draw do
  devise_for :users, controllers: {
    sessions: "customers/sessions", registrations: "customers/registrations", confirmations: "customers/confirmations",
    passwords: "customers/passwords"
  }
  devise_scope :user do
    post "/users/confirmation/confirm", to: "customers/confirmations#confirm", as: :confirm_user_confirmation
  end

  {
    "/produit/spiruline-pure/" => "/boutique/spiruline-paillettes-sachet-100g/",
    "/produit/spiruline-comprimes/" => "/boutique/spiruline-comprimes-100g/",
    "/produit/spirathlon/" => "/boutique/spirathlon-sachet-110g/",
    "/categorie-produit/non-classe/" => "/boutique/",
    "/etiquette-produit/100g-de-spiruline-pure/" => "/boutique/spiruline-paillettes-sachet-100g/",
    "/etiquette-produit/100g-de-spiruline-pure-10g-dacerola-vitamine-c/" => "/boutique/spirathlon-sachet-110g/",
    "/spiruline-proteine/" => "/",
    "/wp-sitemap.xml" => "/sitemap.xml"
  }.each do |from, to|
    get from, to: redirect(to), format: false
  end

  {
    "77" => "/composition/",
    "119" => "/comment-la-consommer/",
    "133" => "/ferme-local/",
    "162" => "/questions/",
    "1776" => "/blog/"
  }.each do |page_id, path|
    get "/", to: redirect(path), constraints: ->(request) { request.query_parameters["page_id"] == page_id }, format: false
  end
  get "/", to: "stockists#legacy", constraints: ->(request) { request.query_parameters["p"] == "2420" }, format: false
  {
    "1782" => Article::MEDIA_PATH,
    "2026" => "/spiruline-et-trail/",
    "2037" => "/spiruline-et-cyclisme/",
    "2107" => "/proteines-que-vous-apporte-vraiment-la-spiruline/"
  }.each do |id, path|
    get "/", to: "articles#legacy", constraints: ->(request) { request.query_parameters["p"] == id },
      defaults: { legacy_path: path }, format: false
  end
  get "/category/media/", to: "articles#legacy", defaults: { legacy_path: Article::MEDIA_PATH }, format: false
  get "/category/alimentation/", to: "articles#legacy",
    defaults: { legacy_path: "/proteines-que-vous-apporte-vraiment-la-spiruline/" }, format: false

  root "home#index"
  get "sitemap.xml", to: "sitemaps#show", defaults: { format: :xml }, format: false
  get "cgv", to: "pages#terms", as: :terms
  get "nous-contacter", to: "contacts#new", as: :contact
  post "nous-contacter", to: "contacts#create"
  get "retractation", to: "withdrawals#new", as: :withdrawal
  post "retractation/verification", to: "withdrawals#review", as: :review_withdrawal
  post "retractation", to: "withdrawals#create"
  get "newsletter/desinscription", to: "newsletter_unsubscriptions#show", as: :newsletter_unsubscribe
  post "newsletter/desinscription", to: "newsletter_unsubscriptions#create"
  get "questions/", to: "pages#questions", as: :questions, trailing_slash: true
  get "ferme-local/", to: "pages#farm", as: :farm, trailing_slash: true
  get "comment-la-consommer/", to: "pages#consumption", as: :consumption, trailing_slash: true
  get "composition/", to: "pages#composition", as: :composition, trailing_slash: true
  get "points-de-vente/", to: "stockists#index", as: :stockists, trailing_slash: true
  get Article::STOCKISTS_PATH, to: "stockists#legacy", format: false
  get "boutique/", to: "products#index", as: :shop, trailing_slash: true
  get "boutique/:slug/", to: "products#show", as: :shop_product, trailing_slash: true
  get "blog/", to: "articles#index", as: :blog, trailing_slash: true, format: false
  get "blog/:slug", to: "articles#show", as: :blog_article, format: false
  Article::LEGACY_PATHS.excluding(Article::STOCKISTS_PATH).each do |path|
    get path, to: "articles#legacy", defaults: { legacy_path: path }, format: false
  end

  resource :cart, only: [ :show, :destroy ] do
    resources :items, only: [ :create, :update, :destroy ], controller: "cart_items", param: :product_id
  end

  post "webhooks/stripe", to: "stripe_webhooks#create", as: :stripe_webhook
  post "webhooks/sendcloud", to: ->(env) { Delivery::SendcloudWebhook.call(env) }, as: :sendcloud_webhook

  resource :commercial_checkout, path: "commande", only: [ :show, :create ], controller: "commercial_checkouts" do
    post :draft, path: "brouillon"
    post :search
    post :quote
    get :status
    post :subscribe_newsletter, path: "newsletter"
    post :prepare_payment
    post :payment
    post :cancel
  end

  get "mes-commandes/rattacher", to: "orders#claim", as: :claim_order
  post "mes-commandes/rattacher", to: "orders#attach"
  get "mes-commandes", to: "orders#index", as: :order_history
  resources :orders, only: :show do
    get :cancel_payment, on: :member
    post :renew, on: :member
  end

  namespace :admin do
    root "dashboard#index"
    resource :annual_report, path: "bilan-annuel", only: :show
    resources :newsletter_subscriptions, path: "newsletter", only: :index do
      get :export, on: :collection
    end
    resource :delivery_preview, only: [ :show, :create ], controller: "delivery_previews" do
      post :select, on: :member
    end
    resources :promotion_codes, only: [ :index, :new, :create, :edit, :update ]
    resources :stockists, path: "points-de-vente", only: [ :index, :new, :create, :edit, :update, :destroy ]
    resources :products, only: [ :index, :new, :create, :edit, :update ] do
      get :preview, on: :member
    end
    resources :articles do
      patch :publish, on: :member
      patch :unpublish, on: :member
    end
    resources :customers, path: "clients", only: [ :index, :show ] do
      get :export, on: :collection
    end
    resources :orders, only: [ :index, :show ] do
      post :prepare_parcel, on: :member
      post :transmit_to_sendcloud, on: :member
      post :refresh_sendcloud_status, on: :member
      patch :block_shipping, on: :member
      patch :release_shipping_hold, on: :member
      patch :mark_sent, on: :member
      patch :mark_done, on: :member
      patch :cancel, on: :member
    end
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  get "manifest.json", to: "rails/pwa#manifest", defaults: { format: :json }, format: false, as: :pwa_manifest
  get "service-worker.js", to: "rails/pwa#service_worker", defaults: { format: :js }, format: false, as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
