defmodule MjwWeb.Bridge.TheaterState do
  # id => conversation_state
  defstruct conversations: %{},
            flash_info: nil,
            flash_error: nil
end

defmodule MjwWeb.Bridge.ConversationState do
  defstruct user: nil,
            last_received: nil,
            total_count: 0,
            unread_count: 0
end

defmodule MjwWeb.Bridge do
  @moduledoc """
  I am the callback module for the bridge theater. only accessable to the owner (user 1)
  """

  use MjwWeb, :theater
  alias MjwWeb.Ids
  alias MjwWeb.Bridge.{TheaterState, ConversationState}
  alias MjwWeb.Components.{App, Bridge}
  alias Mjw.Accounts
  alias Mjw.Accounts.User
  require Logger

  @impl true
  def init(_) do
    Phoenix.PubSub.subscribe(Mjw.PubSub, "conversation_summary")
    {:continue, %TheaterState{}}
  end

  @impl true
  def init_flashes(_theater, _params, %{user: %User{id: 1}}, _seats, _token), do: {:ok, nil}

  @impl true
  def init_flashes(_theater, _params, _session, _seats, _token), do: {:error, :unauthorized}

  @impl true
  def cleanup(_assigns), do: :hibernate

  @impl true
  def handle_info(
        {:conversation_summary,
         %{id: id, last_received: date, unread_count: unread, total_count: total}},
        %TheaterState{conversations: conversations} = assigns
      ) do
    case Accounts.get_user(id) do
      nil ->
        Logger.warning("User by the id: #{id} not found")
        assigns

      %User{} = user ->
        %{
          assigns
          | conversations:
              Map.put(conversations, id, %ConversationState{
                user: user,
                last_received: date,
                unread_count: unread,
                total_count: total
              })
        }
    end
  end

  @impl true
  def handle_post(%{"action" => "edit"}, flashes, assigns, _token) do
    {flashes, assigns}
  end

  @impl true
  def render(%{conversations: conversations, flash_info: info, flash_error: error}) do
    sorted =
      conversations
      |> Map.values()
      |> Enum.sort(fn %ConversationState{last_received: d0},
                      %ConversationState{last_received: d1} ->
        NaiveDateTime.after?(d0, d1)
      end)

    %{
      "_title" => gettext("The Bridge"),
      Ids.flash_info_div() => App.flash(:info, info),
      Ids.flash_error_div() => App.flash(:error, error),
      Ids.inner_content() => Bridge.bridge_page(sorted)
    }
  end
end
