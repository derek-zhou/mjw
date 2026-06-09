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

  def static_paths, do: ~w(js css images favicon.ico robots.txt)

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
      alias Multiplex.{Theater, Seat}
      @behaviour Theater

      @theater_timeout 1200_000

      def kind(), do: Theater
      def previous(), do: MjwWeb.CommonLayout
      def supervisor(), do: MjwWeb.TheaterSupervisor
      def registry(), do: MjwWeb.Theaters
      def cleanup(_assigns), do: :terminate
      def handle_exit(_pid, _reason, assigns), do: assigns
      def timeout(_assigns), do: @theater_timeout
      def handle_info(_msg, assigns), do: assigns
      def dispatch(_params, _flashes, _assigns), do: :ok
      def handle_post(_params, flashes, assigns, _token), do: {flashes, assigns}
      def handle_upload(_data, _attrs, flashes, assigns, _token), do: {flashes, assigns}
      def boot(_arg), do: {:error, :bad_request}
      def start(_path_info, _session, _token), do: {:error, :not_found}
      def init(_arg), do: {:error, :not_found}
      def init_flashes(_assigns, _params, _session, _seats, _token), do: {:ok, nil}
      def render(_assigns), do: raise("render of the dummy theater should not be invoked")

      defoverridable Theater
    end
  end

  def scene do
    quote do
      unquote(verified_routes())

      use Gettext, backend: MjwWeb.Gettext
      alias Multiplex.Scene
      @behaviour Scene

      def kind(), do: Scene
      def previous(), do: nil
      def handle_load(_params, _path_info, _token, _session), do: {:ok, nil}

      def handle_upload(_data, _attrs, _path_info, _token, _session) do
        {:error, "Uploading not supported"}
      end

      def handle_post(_params, _path_info, _token, _session) do
        {:error, "Posting not supported"}
      end

      defoverridable Scene
    end
  end

  def component do
    quote do
      unquote(verified_routes())
      use Gettext, backend: MjwWeb.Gettext
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/live_view/etc.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
