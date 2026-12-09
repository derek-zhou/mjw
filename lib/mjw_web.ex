defmodule MjwWeb do
  @moduledoc """
  The entrypoint for defining your web interface, such
  as controllers, components, channels, and so on.

  This can be used in your application as:

      use MjwWeb, :controller
      use MjwWeb, :html

  The definitions below will be executed for every controller,
  component, etc, so keep them short and clean, focused
  on imports, uses and aliases.

  Do NOT define functions inside the quoted expressions
  below. Instead, define additional modules and import
  those modules here.
  """

  def static_paths, do: ~w(js css images favicon.ico robots.txt uploads)

  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Import common connection and controller functions to use in pipelines
      import Plug.Conn
      import Phoenix.Controller
    end
  end

  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: [:html, :json]
      use Gettext, backend: MjwWeb.Gettext

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: MjwWeb.Endpoint,
        router: MjwWeb.Router,
        statics: MjwWeb.static_paths()
    end
  end

  def theater do
    quote do
      unquote(verified_routes())

      use Gettext, backend: MjwWeb.Gettext
      use Multiplex.Theater

      defp start_me(path, arg) do
        Multiplex.Theater.start(
          __MODULE__,
          path,
          arg,
          MjwWeb.TheaterSupervisor,
          MjwWeb.Theaters
        )
      end
    end
  end

  def scene do
    quote do
      unquote(verified_routes())

      use Gettext, backend: MjwWeb.Gettext
      use Multiplex.Scene
    end
  end

  def component do
    quote do
      unquote(verified_routes())
      use Gettext, backend: MjwWeb.Gettext
    end
  end

  def html do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers())
    end
  end

  defp html_helpers do
    quote do
      # Translation
      use Gettext, backend: MjwWeb.Gettext

      # HTML escaping functionality
      import Phoenix.HTML

      # Common modules used in templates
      alias Phoenix.LiveView.JS

      # Routes generation with the ~p sigil
      unquote(verified_routes())
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/live_view/etc.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
