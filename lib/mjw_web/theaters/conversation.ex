defmodule MjwWeb.Conversation.TheaterState do
  defstruct [
    # the peer user this conversation is about 
    :peer,
    # the map of id -> message for all messages in this conversation
    messages: %{}
  ]
end

defmodule MjwWeb.Conversation.SeatState do
  defstruct [
    # the connected user, could be peer or the superuser
    :user,
    :flash_info,
    :flash_error,
    # the message under drafting in this session. could be nil
    :draft_message,
    # the message id of the message in focus
    :cursor,
    # the message body of the message under cursor
    :body,
    # the html of the message under cursor
    :html
  ]
end

defmodule MjwWeb.Conversation do
  @moduledoc """
  I am the callback module for the conversation theater
  """

  use MjwWeb, :theater
  alias MjwWeb.Ids
  alias MjwWeb.Conversation.{TheaterState, SeatState}
  alias MjwWeb.Components.{App, Conversation}
  alias Mjw.{Accounts, Messages}
  alias Mjw.Accounts.User
  alias Mjw.Messages.Message

  require Logger

  # the message type in database
  @from_me 0
  @from_peer 1

  # the message status in the database
  @draft 0

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def boot(c_id) do
    path = ~p"/conversation/#{c_id}"

    case start_me(path, c_id) do
      {:ok, _pid} -> {:ok, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def init_assigns(c_id) do
    case Accounts.get_user(c_id) do
      nil ->
        {:error, :not_found}

      peer ->
        messages = Messages.all_messages_from(c_id)
        {:ok, %TheaterState{peer: peer, messages: messages}}
    end
  end

  @impl true
  def start(path_info, %{user: user}, _token) do
    case Integer.parse(List.last(path_info)) do
      {c_id, ""} ->
        if user.id == c_id do
          start_me(~p"/conversation/#{c_id}", c_id)
        else
          {:error, :forbidden}
        end

      _ ->
        {:error, :not_found}
    end
  end

  @impl true
  def start(_path_info, _session, _token), do: {:error, :forbidden}

  @impl true
  def init_flashes(
        %TheaterState{messages: messages},
        params,
        %{user: %User{id: 1} = user},
        _token
      ) do
    cursor = params |> Map.get("cursor", "") |> try_parse_integer()
    {:ok, setup_cursor(%SeatState{user: user}, cursor, messages)}
  end

  @impl true
  def init_flashes(
        %TheaterState{messages: messages, peer: %User{id: c_id}},
        params,
        %{user: %User{id: c_id} = user},
        _token
      ) do
    cursor = params |> Map.get("cursor", "") |> try_parse_integer()
    {:ok, setup_cursor(%SeatState{user: user}, cursor, messages)}
  end

  @impl true
  def init_flashes(_theater, _params, _session, _token), do: {:error, :unauthorized}

  @impl true
  def handle_post(
        %{
          "action" => "pick",
          "message-id" => id_str
        },
        %SeatState{cursor: cursor} = flashes,
        %TheaterState{messages: messages} = assigns,
        _token
      ) do
    cursor = try_parse_integer(id_str, cursor)
    {setup_cursor(flashes, cursor, messages), assigns}
  end

  defp try_parse_integer(str) do
    case Integer.parse(str) do
      {int, ""} -> int
      _ -> nil
    end
  end

  defp try_parse_integer(str, alt) do
    case Integer.parse(str) do
      {int, ""} -> int
      _ -> alt
    end
  end

  defp setup_cursor(%SeatState{user: user} = flashes, nil, messages) do
    case last_message_to(user, messages) do
      nil -> %{flashes | cursor: nil, body: nil, html: nil}
      %Message{id: id} -> setup_cursor(flashes, id)
    end
  end

  defp setup_cursor(%SeatState{user: %User{id: 1}} = flashes, cursor, messages) do
    case Map.get(messages, cursor) do
      nil -> setup_cursor(flashes, nil, messages)
      %Message{type: @from_peer, status: @draft} -> setup_cursor(flashes, nil, messages)
      %Message{id: id} -> setup_cursor(flashes, id)
    end
  end

  defp setup_cursor(%SeatState{} = flashes, cursor, messages) do
    case Map.get(messages, cursor) do
      nil -> setup_cursor(flashes, nil, messages)
      %Message{type: @from_me, status: @draft} -> setup_cursor(flashes, nil, messages)
      %Message{id: id} -> setup_cursor(flashes, id)
    end
  end

  defp setup_cursor(flashes, id) do
    %Message{body: body} = Messages.get_message!(id)

    case Messages.preview_body(body) do
      {:ok, html} -> %{flashes | cursor: id, body: body, html: html}
      _ -> %{flashes | cursor: id, body: body, html: "Illegal Markdown syntax"}
    end
  end

  defp last_message_to(%User{id: 1}, messages) do
    keys = messages |> Map.keys() |> Enum.sort(:desc)

    Enum.find_value(keys, nil, fn cursor ->
      case Map.get(messages, cursor) do
        %Message{type: @from_peer, status: @draft} -> nil
        %Message{type: @from_peer} = message -> message
        _ -> nil
      end
    end)
  end

  defp last_message_to(_peer, messages) do
    keys = messages |> Map.keys() |> Enum.sort(:desc)

    Enum.find_value(keys, nil, fn cursor ->
      case Map.get(messages, cursor) do
        %Message{type: @from_me, status: @draft} -> nil
        %Message{type: @from_me} = message -> message
        _ -> nil
      end
    end)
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
    %{
      "_title" => conversation_title(user, peer),
      Ids.flash_info_div() => App.flash(:info, info),
      Ids.flash_error_div() => App.flash(:error, error),
      Ids.header_toolbar() => App.header_toolbar(peer.id),
      Ids.inner_content() => Conversation.conversation_page(peer, user, messages, cursor, html)
    }
  end

  defp conversation_title(%User{id: 1}, %User{id: user_id}) do
    ["user(#{user_id})", gettext("'s conversation with me")]
  end

  defp conversation_title(%User{id: user_id}, _) do
    ["user(#{user_id})", gettext("'s conversation with the host")]
  end
end
