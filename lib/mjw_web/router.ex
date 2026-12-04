defmodule MjwWeb.Router do
  use MjwWeb, :router

  import Phoenix.LiveDashboard.Router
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

  scope "/", MjwWeb do
    pipe_through [:browser]

    get "/", PageController, :index

    match :*, "/common", CommonLayout, nil
    match :*, "/landing", Landing, nil
    match :*, "/conversation/:c_id", Conversation, nil
    match :*, "/waiting_room/:c_id", WaitingRoom, nil
  end

  scope "/dashboard" do
    pipe_through [:browser]
    live_dashboard "/", metrics: MjwWeb.Telemetry
  end
end
