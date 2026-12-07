defmodule RackDesignsWeb.Router do
  use RackDesignsWeb, :router
  import RackDesignsWeb.UserAuth, only: [fetch_user: 2, require_user: 2]

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {RackDesignsWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", RackDesignsWeb do
    pipe_through :browser

    get "/login", SessionController, :new
    post "/login", SessionController, :create
    delete "/logout", SessionController, :delete
  end

  scope "/", RackDesignsWeb do
    pipe_through [:browser, :require_user]

    get "/projects/:id/export/:kind", ExportController, :show
    get "/uploads/:name", UploadController, :show

    live_session :default, on_mount: [{RackDesignsWeb.UserAuth, :require_user}] do
      live "/", ProjectLive.Index, :index
      live "/projects/new", ProjectLive.Index, :new
      live "/projects/:id", ProjectLive.Show, :show
      live "/projects/:id/:tab", ProjectLive.Show, :show
      live "/catalog", CatalogLive.Index, :index
      live "/catalog/new", CatalogLive.Index, :new
      live "/catalog/:id/edit", CatalogLive.Index, :edit
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", RackDesignsWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:rack_designs, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: RackDesignsWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
