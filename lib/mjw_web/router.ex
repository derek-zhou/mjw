defmodule MjwWeb.Router do
  use MjwWeb, :router

  import Multiplex.Plugs

  pipeline :browser do
    plug :accepts, ["html"]
    plug :put_secure_browser_headers
    plug :fetch_cookies
    plug :set_locale, supported_locales: Gettext.known_locales(MjwWeb.Gettext)
    plug :make_session, session_storage: Mjw.Accounts
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", MjwWeb do
    pipe_through [:browser]

    get "/", PageController, :index
    # from cross site post, let user confirm
    # there is no CSRF protection here, in this scope, so don't do meaningful POST
    options "/", PageController, :preflight
    post "/", PageController, :post
  end

  scope "/", MjwWeb do
    alias Multiplex.Controller, as: Multiplex
    alias MjwWeb.{CommonLayout, Bridge, Conversation, Compose, SuperCompose, Landing, Config}

    pipe_through [:browser, :validate_theater]
    match :*, "/common", Multiplex, CommonLayout, alias: false
    match :*, "/landing", Multiplex, Landing, alias: false
    match :*, "/config", Multiplex, Config, alias: false
    match :*, "/compose/:handle", Multiplex, Compose, alias: false
    match :*, "/super_compose/:handle", Multiplex, SuperCompose, alias: false
    match :*, "/bridge", Multiplex, Bridge, alias: false
    match :*, "/conversation/:user_id", Multiplex, Conversation, alias: false
  end

  scope "/api", MjwWeb do
    pipe_through :api
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:mjw, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through [:fetch_session, :protect_from_forgery]

      live_dashboard "/dashboard", metrics: MjwWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
