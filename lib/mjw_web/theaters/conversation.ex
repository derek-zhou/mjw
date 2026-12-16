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
    :editor,
    # the message id of the message in focus
    :cursor,
    # the draft message in editor
    :draft,
    # the message body of the message under cursor
    :body,
    # the html of the message under cursor
    :html,
    # the previous and next conversation id
    :previous,
    :next,
    # whether the editor hold the same content as the draft
    editor_clean?: true
  ]
end

defmodule MjwWeb.Conversation do
  @moduledoc """
  I am the callback module for the conversation theater
  """

  use MjwWeb, :theater
  alias MjwWeb.Conversation.{TheaterState, SeatState}
  alias MjwWeb.Components.Conversation
  alias Mjw.{Accounts, Messages, MultiMd}
  alias Mjw.Accounts.User
  alias Mjw.Messages.Message

  require Logger

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def init_assigns(peer) do
    {:ok, %TheaterState{peer: peer, messages: Messages.all_messages_from(peer)}}
  end

  @impl true
  def pre_flight(_path_info, %{user: %User{id: 1}}, _token), do: :ok

  @impl true
  def pre_flight(path_info, %{user: %User{id: user_id}}, _token) do
    case Integer.parse(List.last(path_info)) do
      {^user_id, ""} -> :ok
      _ -> {:error, :forbidden}
    end
  end

  @impl true
  def pre_flight(_path_info, _session, _token), do: {:error, :forbidden}

  @impl true
  def start(path_info) do
    with {c_id, ""} <- Integer.parse(List.last(path_info)),
         peer when peer != nil <- Accounts.get_user(c_id) do
      start_me(~p"/conversation/#{c_id}", peer)
    else
      _ ->
        {:error, :not_found}
    end
  end

  @impl true
  def init_flashes(
        flashes,
        %TheaterState{messages: messages, peer: peer},
        _params,
        %{user: user} = session,
        _token
      ) do
    flashes = if flashes, do: flashes, else: %SeatState{}

    cond do
      Accounts.is_host?(user) ->
        {:ok,
         %{flashes | user: user, flash_info: nil, flash_error: nil}
         |> add_iterator(session, peer.id)
         |> init_cursor(messages)
         |> maybe_open_editor()}

      Accounts.same_user?(user, peer) ->
        {:ok,
         %{flashes | user: user, flash_info: nil, flash_error: nil}
         |> init_cursor(messages)
         |> maybe_open_editor()}

      true ->
        {:error, :unauthorized}
    end
  end

  @impl true
  def init_flashes(_flashes, _assigns, _params, _session, _token) do
    {:error, :unauthorized}
  end

  @impl true
  def seat_cleanup(%SeatState{editor: nil}, _assigns), do: :ok

  @impl true
  def seat_cleanup(%SeatState{editor_clean?: true}, _assigns), do: :ok

  @impl true
  def seat_cleanup(
        %SeatState{user: user, editor: editor, draft: nil},
        %TheaterState{peer: peer}
      ) do
    # best efort to create the draft
    Messages.create_draft(MultiMd.to_text(editor), user, peer)
    :ok
  end

  @impl true
  def seat_cleanup(%SeatState{user: user, editor: editor, draft: draft}, _assigns) do
    # best efort to save the draft
    Messages.update_draft(draft, user, MultiMd.to_text(editor))
    :ok
  end

  @impl true
  def handle_post(
        %{"action" => "pick", "message_id" => id_str},
        %SeatState{} = flashes,
        %TheaterState{messages: messages} = assigns,
        _token
      ) do
    with cursor when cursor != nil <- try_parse_integer(id_str),
         message when message != nil <- Map.get(messages, cursor) do
      {setup_flashes(flashes, message), assigns}
    else
      _ ->
        {%{flashes | flash_error: dgettext("errors", "Message not found")}, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "profile"},
        %SeatState{user: %User{id: 1}} = flashes,
        %TheaterState{peer: peer} = assigns,
        _token
      ) do
    %Message{body: body} = draft = Messages.get_profile(peer)
    editor = MultiMd.from_text(body)
    {%{flashes | draft: draft, editor: editor, editor_clean?: true}, assigns}
  end

  @impl true
  def handle_post(%{"action" => "write"}, %SeatState{} = flashes, assigns, _token) do
    # open the editor with a blank slate
    {%{flashes | editor: MultiMd.from_text(""), editor_clean?: true, draft: nil}, assigns}
  end

  @impl true
  def handle_post(%{"action" => "discard"}, %SeatState{} = flashes, assigns, _token) do
    # discard the editor content
    {%{flashes | editor: nil}, assigns}
  end

  @impl true
  def handle_post(%{"action" => "save"}, %SeatState{} = flashes, assigns, _token) do
    # create the draft message then save
    with {:ok, flashes, assigns} <- do_save_draft(flashes, assigns) do
      {%{flashes | flash_info: gettext("Draft saved")}, assigns}
    else
      {:error, flashes, assigns} -> {flashes, assigns}
    end
  end

  @impl true
  def handle_post(%{"action" => "send"}, %SeatState{} = flashes, assigns, _token) do
    # create the draft message, save then send
    with {:ok, flashes, assigns} <- do_save_draft(flashes, assigns),
         {:ok, flashes, assigns} <- do_send_draft(flashes, assigns) do
      {%{flashes | flash_info: gettext("Message sent")}, assigns}
    else
      {:error, flashes, assigns} -> {flashes, assigns}
    end
  end

  @impl true
  def handle_post(%{"action" => "delete"}, %SeatState{} = flashes, assigns, _token) do
    # delete the draft message
    with {:ok, flashes, assigns} <- do_delete_draft(flashes, assigns) do
      {%{flashes | flash_info: gettext("Draft deleted")}, assigns}
    else
      {:error, flashes, assigns} -> {flashes, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "set_cursor", "value" => str},
        %SeatState{editor: editor} = flashes,
        assigns,
        _token
      ) do
    # set the cursor at location
    if editor do
      {%{flashes | editor: MultiMd.set_cursor(editor, try_parse_integer(str))}, assigns}
    else
      {flashes, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "insert_after"},
        %SeatState{editor: editor} = flashes,
        assigns,
        _token
      ) do
    # insert text into the editor
    if editor do
      {%{flashes | editor: MultiMd.insert_after(editor), editor_clean?: false}, assigns}
    else
      {flashes, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "replace_with", "value" => text},
        %SeatState{editor: editor, editor_clean?: clean?} = flashes,
        assigns,
        _token
      ) do
    # update text in the editor
    if editor do
      {editor, updated?} = MultiMd.replace_with(editor, text)
      {%{flashes | editor: editor, editor_clean?: clean? && !updated?}, assigns}
    else
      {flashes, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "move_up"},
        %SeatState{editor: editor, editor_clean?: clean?} = flashes,
        assigns,
        _token
      ) do
    # move text in the editor
    if editor do
      {editor, updated?} = MultiMd.move_up(editor)
      {%{flashes | editor: editor, editor_clean?: clean? && !updated?}, assigns}
    else
      {flashes, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "move_down"},
        %SeatState{editor: editor, editor_clean?: clean?} = flashes,
        assigns,
        _token
      ) do
    # move text in the editor
    if editor do
      {editor, updated?} = MultiMd.move_down(editor)
      {%{flashes | editor: editor, editor_clean?: clean? && !updated?}, assigns}
    else
      {flashes, assigns}
    end
  end

  defp try_parse_integer(nil), do: nil

  defp try_parse_integer(str) do
    case Integer.parse(str) do
      {int, ""} -> int
      _ -> nil
    end
  end

  defp init_cursor(%SeatState{user: user} = flashes, messages) do
    case last_message(user, messages) do
      nil -> %{flashes | cursor: nil}
      message -> setup_flashes(flashes, message)
    end
  end

  defp maybe_open_editor(%SeatState{editor: nil, cursor: nil} = flashes) do
    %{flashes | editor: MultiMd.from_text(""), editor_clean?: true, draft: nil}
  end

  defp maybe_open_editor(flashes), do: flashes

  defp setup_flashes(
         %SeatState{user: user, editor: editor} = flashes,
         %Message{id: cursor} = message
       ) do
    cond do
      Messages.editable?(message, user) && editor == nil ->
        %Message{body: body} = draft = Messages.get_message!(cursor)
        editor = MultiMd.from_text(body)
        html = MultiMd.to_html(editor)

        %{
          flashes
          | cursor: cursor,
            draft: draft,
            body: body,
            html: html,
            editor: editor,
            editor_clean?: true
        }

      Messages.visible?(message, user) ->
        %Message{body: body} = Messages.get_message!(cursor)
        html = MultiMd.text_to_html(body)
        %{flashes | cursor: cursor, body: body, html: html}

      true ->
        %{flashes | flash_error: dgettext("errors", "Message not found")}
    end
  end

  defp last_message(user, messages) do
    messages
    |> Map.values()
    |> Enum.filter(&Messages.visible?(&1, user))
    |> Enum.reduce(nil, &later_message/2)
  end

  defp later_message(this, nil), do: this

  defp later_message(%Message{updated_at: date1} = this, %Message{updated_at: date2} = last) do
    if NaiveDateTime.before?(date1, date2), do: last, else: this
  end

  defp find_order(user, messages) do
    messages
    |> Map.values()
    |> Enum.filter(&Messages.visible?(&1, user))
    |> Enum.sort(fn %Message{updated_at: date1}, %Message{updated_at: date2} ->
      not NaiveDateTime.before?(date1, date2)
    end)
    |> Enum.map(fn %Message{id: id} -> id end)
  end

  defp do_delete_draft(%SeatState{draft: nil} = flashes, assigns) do
    {:ok, %{flashes | editor: nil}, assigns}
  end

  defp do_delete_draft(
         %SeatState{draft: draft, user: user, cursor: cursor} = flashes,
         %TheaterState{messages: messages} = assigns
       ) do
    case Messages.delete_draft(draft, user) do
      {:ok, %Message{id: ^cursor}} ->
        messages = Map.delete(messages, cursor)

        flashes =
          %{flashes | editor: nil}
          |> init_cursor(messages)
          |> maybe_open_editor()

        {:ok, flashes, %{assigns | messages: messages}}

      {:ok, %Message{id: cursor}} ->
        messages = Map.delete(messages, cursor)
        {:ok, %{flashes | editor: nil}, %{assigns | messages: messages}}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  defp do_save_draft(
         %SeatState{user: user, editor: editor, draft: nil} = flashes,
         %TheaterState{peer: peer, messages: messages} = assigns
       ) do
    case Messages.create_draft(MultiMd.to_text(editor), user, peer) do
      {:ok, %Message{id: id} = message} ->
        assigns = %{assigns | messages: Map.put(messages, id, message)}
        {:ok, %{flashes | draft: message, editor: editor, editor_clean?: true}, assigns}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  defp do_save_draft(
         %SeatState{user: user, editor: editor, draft: draft, cursor: cursor} = flashes,
         %TheaterState{messages: messages} = assigns
       ) do
    body = MultiMd.to_text(editor)
    html = MultiMd.to_html(editor)

    case Messages.update_draft(draft, user, body) do
      {:ok, %Message{id: ^cursor} = message} ->
        assigns = %{assigns | messages: Map.put(messages, cursor, message)}

        {:ok,
         %{flashes | draft: message, editor: editor, editor_clean?: true, body: body, html: html},
         assigns}

      {:ok, %Message{id: id} = message} ->
        assigns = %{assigns | messages: Map.put(messages, id, message)}
        {:ok, %{flashes | draft: message, editor: editor, editor_clean?: true}, assigns}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  defp do_send_draft(
         %SeatState{user: user, draft: draft} = flashes,
         %TheaterState{messages: messages} = assigns
       ) do
    case Messages.send_draft(draft, user) do
      {:ok, %Message{id: cursor, body: body} = message} ->
        html = MultiMd.text_to_html(body)
        flashes = %{flashes | editor: nil, cursor: cursor, body: body, html: html}
        {:ok, flashes, %{assigns | messages: Map.put(messages, cursor, message)}}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  @impl true
  def render(%{peer: peer, user: user, messages: messages, editor: editor} = assigns) do
    assigns = Map.put(assigns, :order, find_order(user, messages))

    %{
      "_title" => conversation_title(user, peer, editor),
      "_" => Conversation.conversation_page(assigns)
    }
  end

  defp conversation_title(%User{id: 1}, %User{id: 1}, editor) do
    [gettext("my conversation with myself"), editor_title(editor)]
  end

  defp conversation_title(%User{id: 1}, %User{id: user_id}, editor) do
    [gettext("my conversation with "), "user(#{user_id})", editor_title(editor)]
  end

  defp conversation_title(_, _, editor) do
    [gettext("my conversation with the host"), editor_title(editor)]
  end

  defp editor_title(nil), do: gettext(" [viewing]")

  defp editor_title(_), do: gettext(" [editing]")

  defp add_iterator(%SeatState{} = flashes, %{conversations: conversations}, cursor) do
    {next, previous} = find_neighbor(conversations, cursor)
    %{flashes | next: next, previous: previous}
  end

  defp add_iterator(flashes, _session, _cursor), do: flashes

  defp find_neighbor([next, cursor, previous | _tail], cursor), do: {next, previous}
  defp find_neighbor([next, cursor], cursor), do: {next, nil}
  defp find_neighbor([cursor, previous | _tail], cursor), do: {nil, previous}
  defp find_neighbor([_last], _cursor), do: {nil, nil}
  defp find_neighbor([], _cursor), do: {nil, nil}
  defp find_neighbor([_head | tail], cursor), do: find_neighbor(tail, cursor)
end
