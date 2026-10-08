defmodule MjwWeb.Router do
  use MjwWeb, :router

  import Multiplex.Plugs

  pipeline :browser do
    plug :accepts, ["html"]
    plug :put_secure_browser_headers
    plug :fetch_cookies
    plug :set_locale, supported_locales: Gettext.known_locales(MjwWeb.Gettext)
    plug :make_session, session_storage: Mjw.Accounts
    plug :validate_theater
    plug :theater_dispatch, registry: MjwWeb.Theaters
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", MjwWeb do
    pipe_through [:browser]

    get "/", PageController, :index

    match :*, "/common", CommonLayout, nil
    match :*, "/landing", Landing, nil
    match :*, "/config", Config, nil
    match :*, "/compose/:handle", Compose, nil
    match :*, "/conversation/:user_id", Conversation, nil
  end

  scope "/api", MjwWeb do
    pipe_through :api

    options "/", PageController, :preflight
    post "/", PageController, :post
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
