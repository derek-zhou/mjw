defmodule MjwWeb.Conversation.TheaterState do
  defstruct messages: %{}, peer: nil
end

defmodule MjwWeb.Conversation.SeatState do
  defstruct user: nil,
            cursor: 0,
            body: "",
            html: nil,
            flash_info: nil,
            flash_error: nil
end

defmodule MjwWeb.Conversation do
  @moduledoc """
  I am the callback module for the conversation theater
  """

  use MjwWeb, :theater
  alias MjwWeb.{Ids, Bridge, Compose, SuperCompose}
  alias MjwWeb.Conversation.{TheaterState, SeatState}
  alias MjwWeb.Components.{App, Conversation}
  alias Mjw.{Accounts, Messages}
  alias Mjw.Accounts.User
  alias Mjw.Messages.Message
  alias Multiplex.{Html, CustomAction}

  require Logger

  @impl true
  # conversation 1 would mean conversation to oneself, forbidden for now
  def boot(1), do: {:error, :forbidden}

  def boot(c_id) do
    path = ~p"/conversation/#{c_id}"

    case Theater.start(__MODULE__, path, c_id) do
      {:ok, _pid} -> {:ok, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def init(1), do: {:error, :forbidden}

  def init(c_id) do
    case Accounts.get_user(c_id) do
      nil ->
        {:error, :not_found}

      peer ->
        messages = Messages.all_messages_from(c_id)
        Bridge.summarize(c_id, messages)
        {:ok, %TheaterState{peer: peer, messages: messages}}
    end
  end

  @impl true
  def init_flashes(
        %TheaterState{messages: messages},
        params,
        %{user: %User{id: 1} = user},
        _seats,
        _token
      ) do
    cursor = params |> Map.get("cursor", "") |> try_parse_integer(0)
    {:ok, setup_cursor(%SeatState{user: user}, cursor, messages)}
  end

  @impl true
  def init_flashes(
        %TheaterState{messages: messages, peer: %User{id: c_id}},
        params,
        %{user: %User{id: c_id} = user},
        _seats,
        _token
      ) do
    cursor = params |> Map.get("cursor", "") |> try_parse_integer(0)
    {:ok, setup_cursor(%SeatState{user: user}, cursor, messages)}
  end

  @impl true
  def init_flashes(_theater, _params, _session, _seats, _token), do: {:error, :unauthorized}

  @impl true
  def handle_info(
        {:message_updated, message},
        %TheaterState{peer: peer, messages: messages} = assigns
      ) do
    messages = Map.put(messages, message.id, message)
    Bridge.summarize(peer.id, messages)
    %{assigns | messages: messages}
  end

  @impl true
  def handle_info(
        {:message_deleted, message},
        %TheaterState{peer: peer, messages: messages} = assigns
      ) do
    messages = Map.delete(messages, message.id)
    Bridge.summarize(peer.id, messages)
    %{assigns | messages: messages}
  end

  @impl true
  def handle_post(
        %{
          "action" => "pick",
          "message-id" => id_str
        },
        %SeatState{user: user, cursor: cursor} = flashes,
        %TheaterState{messages: messages} = assigns,
        _token
      ) do
    messages =
      case Map.fetch(messages, cursor) do
        :error -> messages
        {:ok, message} -> Map.put(messages, cursor, Messages.mark_read(message, user))
      end

    cursor = try_parse_integer(id_str, cursor)
    {setup_cursor(flashes, cursor, messages), %{assigns | messages: messages}}
  end

  @impl true
  def dispatch(
        %{"action" => "compose"},
        %SeatState{user: %User{id: 1}},
        %TheaterState{peer: %User{id: user_id}}
      ) do
    case SuperCompose.boot(%Message{user_id: user_id}) do
      {:ok, path} -> {:redirect, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def dispatch(
        %{"action" => "compose"},
        _flashes,
        %TheaterState{peer: %User{id: user_id}}
      ) do
    case Compose.boot(%Message{user_id: user_id}) do
      {:ok, path} -> {:redirect, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def dispatch(
        %{"action" => "reply", "target" => str},
        %SeatState{user: %User{id: user_id}},
        _assigns
      ) do
    composer = if user_id == 1, do: SuperCompose, else: Compose

    case Integer.parse(str) do
      {id, ""} ->
        case Messages.get_message(id) do
          nil ->
            {:error, :bad_request}

          message ->
            m = Messages.reply_message(message)

            case composer.boot(m) do
              {:ok, path} -> {:redirect, path}
              {:error, reason} -> {:error, reason}
            end
        end

      _ ->
        {:error, :bad_request}
    end
  end

  @impl true
  def dispatch(
        %{"action" => "edit", "target" => str},
        %SeatState{user: %User{id: user_id}},
        _assigns
      ) do
    composer = if user_id == 1, do: SuperCompose, else: Compose

    case Integer.parse(str) do
      {id, ""} ->
        case Messages.get_message(id) do
          nil ->
            {:error, :bad_request}

          message ->
            case composer.boot(message) do
              {:ok, path} -> {:redirect, path}
              {:error, reason} -> {:error, reason}
            end
        end

      _ ->
        {:error, :bad_request}
    end
  end

  @impl true
  def dispatch(_params, _flashes, _assigns), do: :ok

  defp try_parse_integer(str, alt) do
    case Integer.parse(str) do
      {int, ""} -> int
      _ -> alt
    end
  end

  defp setup_cursor(%SeatState{} = flashes, cursor, messages) do
    case last_message_from(messages, cursor) do
      nil ->
        %{flashes | cursor: 0, body: "", html: nil}

      %Message{id: id, body: body} ->
        case Messages.preview_body(body) do
          {:ok, html} -> %{flashes | body: body, html: html, cursor: id}
          _ -> %{flashes | body: body, flash_error: dgettext("error", "Illegal Markdown syntax")}
        end
    end
  end

  defp last_message_from(messages, cursor) do
    case Map.get(messages, cursor) do
      nil ->
        case Map.keys(messages) do
          [] -> nil
          ids -> Messages.get_message!(Enum.max(ids))
        end

      _ ->
        Messages.get_message!(cursor)
    end
  end

  @impl true
  def render(%{
        peer: peer,
        user: user,
        cursor: cursor,
        html: html,
        messages: messages,
        flash_info: info,
        flash_error: error
      }) do
    tree = Messages.threading(messages)

    %{
      "_title" => conversation_title(user, peer),
      Ids.flash_info_div() => App.flash(:info, info),
      Ids.flash_error_div() => App.flash(:error, error),
      Ids.header_toolbar() => header_toolbar(peer.id),
      Ids.inner_content() =>
        Conversation.conversation_page(peer, user, tree, messages, cursor, html)
    }
  end

  defp header_toolbar(id) do
    [
      {:a, ["\u{1F4DD}", CustomAction.get(~p"/conversation/#{id}?action=compose")],
       class: "button"},
      {:a, "\u{1F527}", href: ~p"/config", class: "button"}
    ]
  end

  defp conversation_title(%User{id: 1}, %User{name: name}) do
    [Html.escape(name), gettext("'s conversation with me")]
  end

  defp conversation_title(%User{name: name}, _) do
    [Html.escape(name), gettext("'s conversation with the host")]
  end
end
