Rails.application.routes.draw do

  # Route concerns - the routes behind the controller concerns of the same
  # purpose (Versionable, Importable, ExportableResource, CopyableResource
  # and WorkflowTransitionActions).
  concern :versionable do
    member do
      get  'versions/:version_id',         action: :show_version,    as: :version
      post 'versions/:version_id/restore', action: :restore_version, as: :restore_version
    end
  end

  concern :importable do
    collection do
      get :import
      post :import, action: :create_import
    end
  end

  concern :exportable do
    collection do
      get :export
    end
  end

  concern :copyable do
    collection do
      get :copy
      post :copy, action: :create_copies
    end
  end

  concern :transitionable do
    member do
      post 'transitions/:transition_id', action: :perform_transition, as: :perform_transition
    end
  end

  scope "(:locale)", locale: /#{I18n.available_locales.join("|")}/ do
    get 'site/home'
    get 'site/help'
    get 'site/about'
    get 'site/contact'
    get 'site/test_icons'

    # Devise routes
    devise_for :users, controllers: {
      sessions: 'users/sessions'
    }

    # Additional routes for users UI. :edit/:update are the profile fields
    # (job title, time zone, preferred locale, avatar) only - Devise's own
    # routes above cover account/security (email, password), and remain the
    # only way to change those.
    resources :users, only: [:show, :index, :edit, :update], concerns: :versionable

    # App wide resources
    resources :projects, concerns: :versionable do
      collection do
        get "select"
        post "set"
      end

      # Project nested index routes
      resources :tags, only: [:index], concerns: %i[importable exportable]
      resources :documents, only: [:index], concerns: :exportable
      resources :doc_types, only: [:index], concerns: :exportable
      # INSERTION POINT 2 FOR MODULE GENERATOR
      # (the module generator adds each module's empty namespace here)
      namespace :process_engineering do
      end

      namespace :instrument do
      end

      resources :cable_types, only: [:index], concerns: :exportable

      # Project nested routes
      resources :disciplines, shallow: true, concerns: :versionable do
        get :schema, on: :member, constraints: { format: 'json' }
      end
      # Namespace for change management
      namespace :change_management do
        resources :requests, shallow: true, concerns: %i[versionable transitionable]
        resources :proposals, shallow: true, concerns: :transitionable
        resources :orders, shallow: true, concerns: :transitionable
      end
      resources :locations, shallow: true, concerns: %i[importable exportable versionable]
    end # project nested routes

    resources :disciplines, shallow: true, only: [] do
      # Discipline nested routes
      # INSERTION POINT 1 FOR MODULE GENERATOR
      # (the module generator adds each module's empty namespace here)
      namespace :process_engineering do
      end

      namespace :instrument do
      end

      resources :tags, concerns: %i[importable exportable versionable] do
        collection do
          get :parent_search
        end
      end
      resources :documents, shallow: true, concerns: %i[exportable versionable] do
        member do
          get :export_content
        end
        # Document nested resources
        resources :issues, concerns: :transitionable do
          # Issue nested resources
          member do
            get  'transition_events/:event_id/snapshot', action: :show_snapshot, as: :snapshot
            get  'transition_events/:event_id/export', action: :export_snapshot, as: :export_snapshot
          end
        end
      end # document nested routes
      resources :doc_types, concerns: %i[importable exportable copyable versionable]
      resources :cable_types, concerns: %i[importable exportable copyable versionable]
      namespace :electrical do
        resources :circuits, :demands, only: [:index], concerns: :exportable
      end
    end # discipline nested routes

    # Tag nested routes
    resources :tags, shallow: true, only: [] do
      namespace :electrical do
        # Demands are special case, not tagable but require tagable for create and update,
        # nested under tag for this requirement.
        resources :demands, except: [:index], concerns: :versionable
      end
    end # tag nested routes

    # Tagable routes
    resources :tags, only: [] do
      resource :tagable, concerns: :versionable
    end
    resources :disciplines, only: [] do
      resource :tagable, only: [:new, :create], controller: :tagables
    end
    resources :disciplines, only: [] do
      resources :tagables, only: [:index], concerns: %i[importable exportable copyable]
    end

    # Child-of-tagable routes: models that belong to one specific tagable instance
    # (not a discipline), scoped only by that parent.
    namespace :electrical do
      resources :switchboards, only: [] do
        resources :circuits, shallow: true, concerns: %i[exportable versionable]
      end
    end

    # Document and issue nested routes - empty until the scaffold generator
    # adds a resource nested under one of them.
    resources :documents, shallow: true, only: [] do
    end # document nested routes

    resources :issues, shallow: true, only: [] do
    end # issue nested routes

    # Spreadsheet import wizard - generic across every importer (see
    # Import::Base's registry): only the upload entry point is model-specific
    # (a plain import/create_import action pair on that model's own
    # controller, mixed in via the Importable concern - see TagsController);
    # everything from here on operates on the Import::Batch itself.
    namespace :import do
      resources :batches, only: [:show, :update, :destroy] do
        member do
          post :commit
          patch :refresh_file
          patch :back_to_mapping
        end
      end
    end

    # Global resource routes
    resources :source_formats, concerns: :versionable
    resources :swatches, concerns: :versionable
    resources :workflows do
      # Stages/transitions are managed inline on the Workflow's own show
      # page (no index/show of their own) - shallow so edit/update/destroy
      # don't need workflow_id in the URL, matching this file's own
      # convention elsewhere (disciplines, documents, ...).
      resources :stages, shallow: true, controller: "workflows/stages",
        only: [:new, :create, :edit, :update, :destroy]
      resources :transitions, shallow: true, controller: "workflows/transitions",
        only: [:new, :create, :edit, :update, :destroy]
      member do
        post :clone_to_project
      end
    end
    resources :compliance_strategies do
      resources :steps, shallow: true, controller: "compliance_strategies/steps",
        only: [:new, :create, :edit, :update, :destroy]
    end
    # Insertion point for non-nested routes

    # Routes for the RBAC system.
    # Destroy requires both the role id and the user id to allow rolify to remove the correct HABTM entry.
    resources :users, only: [] do
      resources :roles, only: [:destroy]
    end
    # Role creation is attached to the index view for global and resource wide roles.
    resources :roles, only: [:index, :create]
  end

# Defines the root path route ("/")
  root to: 'site#home'

  # Error handling - custom error pages
  match '/403', to: 'errors#forbidden', via: :all, as: :forbidden
  match '/404', to: 'errors#not_found', via: :all, as: :not_found
  match '/409', to: 'errors#conflict', via: :all, as: :conflict
  match '/422', to: 'errors#unprocessable_entity', via: :all, as: :unprocessable_entity
  match '/500', to: 'errors#internal_server_error', via: :all, as: :internal_server_error

  # Handle Chrome DevTools JSON request
  get "/.well-known/appspecific/com.chrome.devtools.json", to: proc { [200, { "Content-Type" => "application/json" }, []] }

  # Catch-all route for 404s - must be last
  match '*unmatched', to: 'errors#not_found', via: :all
end
