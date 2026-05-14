defmodule MjwWeb.Bridge.TheaterState do
  defstruct active_conversations: [],
            flash_info: nil,
            flash_error: nil
end

defmodule MjwWeb.Bridge do
  @moduledoc """
  I am the callback module for the bridge theater
  """

  use MjwWeb, :theater
  alias MjwWeb.Ids
  alias MjwWeb.Bridge.TheaterState
  alias MjwWeb.Components.App
  alias Mjw.Accounts.User

  @impl true
  def init(_), do: {:ok, %TheaterState{}}

  @impl true
  def init_flashes(_theater, _params, %{user: %User{id: 1}}, _seats), do: {:ok, nil}

  @impl true
  def init_flashes(_theater, _params, _session, _seats), do: {:error, :unauthorized}

  @impl true
  def cleanup(_assigns), do: :hibernate

  @impl true
  def handle_post(%{"action" => "edit"}, flashes, assigns, _token) do
    {flashes, assigns}
  end

  @impl true
  def render(%{flash_info: info, flash_error: error}) do
    %{
      "_title" => gettext("The Bridge"),
      Ids.flash_info_div() => App.flash(:info, info),
      Ids.flash_error_div() => App.flash(:error, error),
      Ids.inner_content() => []
    }
  end
end
