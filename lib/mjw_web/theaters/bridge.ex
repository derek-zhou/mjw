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
  alias MjwWeb.{Ids, SuperCompose, Conversation}
  alias MjwWeb.Bridge.{TheaterState, ConversationState}
  alias MjwWeb.Components.{App, Bridge}
  alias Mjw.{Accounts, Messages}
  alias Mjw.Accounts.User
  alias Mjw.Messages.Message
  alias Multiplex.CustomAction
  require Logger

  @impl true
  def init(_) do
    Phoenix.PubSub.subscribe(Mjw.PubSub, "conversation_summary")
    {:continue, %TheaterState{}}
  end

  @impl true
  def handle_continue(%TheaterState{} = assigns) do
    # boot all conversations. they will report back their statistics
    # it is better to go over the database ourselves: no risk of race condition
    # it may seem wasteful but idle conversation will idle out
    Enum.each(Accounts.all_conversation_ids(), &Conversation.boot(&1))
    assigns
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
  def dispatch(%{"action" => "compose"}, _flashes, _assigns) do
    case SuperCompose.boot(%Message{}) do
      {:ok, path} -> {:redirect, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def dispatch(_params, _flashes, _assigns), do: :ok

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
      Ids.header_toolbar() => header_toolbar(),
      Ids.inner_content() => Bridge.bridge_page(sorted)
    }
  end

  defp header_toolbar() do
    [
      {:a, ["\u{1F4DD}", CustomAction.get(~p"/bridge?action=compose")], class: "button"},
      {:a, "\u{1F527}", href: ~p"/config", class: "button"}
    ]
  end

  @doc """
  broadcast a summary for a conversation, returns :ok
  """
  def summarize(id, messages) do
    past = NaiveDateTime.from_gregorian_seconds(0)

    {date, unread, total} =
      Enum.reduce(messages, {past, 0, 0}, fn message, {date, unread, total} ->
        {later_of(date, message.updated_at),
         if(Messages.message_status(message) == :unread, do: unread + 1, else: unread), total + 1}
      end)

    Phoenix.PubSub.broadcast(Mjw.PubSub, "conversation_summary", %{
      id: id,
      last_received: date,
      unread_count: unread,
      total_count: total
    })
  end

  defp later_of(date0, date1) do
    case NaiveDateTime.before?(date0, date1) do
      true -> date1
      false -> date0
    end
  end
end
