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
    # the message id of the message in editing
    :edit_cursor,
    # the message id of the message in focus
    :focus_cursor,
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
  alias Mjw.{Accounts, Messages, MultiMd}
  alias Mjw.Accounts.User
  alias Mjw.Messages.Message

  require Logger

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
  def init_assigns(peer) do
    {:ok, %TheaterState{peer: peer, messages: Messages.all_messages_from(peer)}}
  end

  @impl true
  def start(path_info) do
    with {c_id, ""} <- Integer.parse(List.last(path_info)),
         peer when peer != nil <- Accounts.get_user(c_id) do
      start_me(~p"/conversation/#{c_id}", c_id)
    else
      _ ->
        {:error, :not_found}
    end
  end

  @impl true
  def init_flashes(
        %TheaterState{messages: messages, peer: peer},
        params,
        %{user: user},
        _token
      ) do
    if Accounts.is_host?(user) || Accounts.same_user?(user, peer) do
      cursor = params |> Map.get("cursor", "") |> try_parse_integer()
      {:ok, %SeatState{user: user} |> setup_cursor(cursor, messages) |> maybe_open_editor()}
    else
      {:error, :unauthorized}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "pick", "message-id" => id_str},
        %SeatState{focus_cursor: cursor} = flashes,
        %TheaterState{messages: messages} = assigns,
        _token
      ) do
    # change foocus_cursor
    {setup_cursor(flashes, try_parse_integer(id_str, cursor), messages), assigns}
  end

  @impl true
  def handle_post(%{"action" => "write"}, %SeatState{} = flashes, assigns, _token) do
    # open the editor with a blank slate
    {%{flashes | editor: %MultiMd{}, edit_cursor: nil}, assigns}
  end

  @impl true
  def handle_post(%{"action" => "discard"}, %SeatState{} = flashes, assigns, _token) do
    # discard the editor content
    {%{flashes | editor: nil, edit_cursor: nil}, assigns}
  end

  @impl true
  def handle_post(
        %{"action" => "edit"},
        %SeatState{user: user, focus_cursor: cursor, body: body} = flashes,
        %TheaterState{messages: messages} = assigns,
        _token
      ) do
    # edit the draft at the current focuscursor
    if Messages.editable?(Map.get(messages, cursor), user) do
      {%{flashes | edit_cursor: cursor, editor: MultiMd.from_text(body)}, assigns}
    else
      {%{flashes | flash_error: dgettext("error", "Not authorized")}, assigns}
    end
  end

  @impl true
  def handle_post(%{"action" => "save"}, flashes, assigns, _token) do
    # create the draft message then save
    case do_save_draft(flashes, assigns) do
      {:ok, flashes, assigns} ->
        {%{flashes | flash_info: gettext("Message saved")}, assigns}

      {:error, flashes, assigns} ->
        {flashes, assigns}
    end
  end

  @impl true
  def handle_post(%{"action" => "send"}, flashes, assigns, _token) do
    # create the draft message, save then send
    with {:ok, flashes, assigns} <- do_save_draft(flashes, assigns),
         {:ok, flashes, assigns} <- do_send_draft(flashes, assigns) do
      {%{flashes | flash_info: gettext("Message sent")}, assigns}
    else
      {:error, flashes, assigns} -> {flashes, assigns}
    end
  end

  @impl true
  def handle_post(%{"action" => "delete"}, flashes, assigns, _token) do
    # delete the draft message
    case do_delete_draft(flashes, assigns) do
      {:ok, %SeatState{focus_cursor: cursor} = flashes,
       %TheaterState{messages: messages} = assigns} ->
        flashes = %{flashes | flash_info: gettext("Draft deleted")}
        # because of the delete, the cursor may need to move
        {setup_cursor(flashes, cursor, messages), assigns}

      {:error, flashes, assigns} ->
        {flashes, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "insert_after", "value" => text, "name" => str},
        %SeatState{editor: editor} = flashes,
        assigns,
        _token
      ) do
    # insert text into the editor
    {%{flashes | editor: MultiMd.insert_after(editor, text, try_parse_integer(str))}, assigns}
  end

  @impl true
  def handle_post(
        %{"action" => "replace_with", "value" => text, "name" => str},
        %SeatState{editor: editor} = flashes,
        assigns,
        _token
      ) do
    # update text in the editor
    {%{flashes | editor: MultiMd.replace_with(editor, text, try_parse_integer(str))}, assigns}
  end

  @impl true
  def handle_post(
        %{"action" => "delete_text", "name" => str},
        %SeatState{editor: editor} = flashes,
        assigns,
        _token
      ) do
    # update text in the editor
    {%{flashes | editor: MultiMd.delete(editor, try_parse_integer(str))}, assigns}
  end

  @impl true
  def handle_post(
        %{"action" => "move_up", "name" => str},
        %SeatState{editor: editor} = flashes,
        assigns,
        _token
      ) do
    # update text in the editor
    {%{flashes | editor: MultiMd.move_up(editor, try_parse_integer(str))}, assigns}
  end

  @impl true
  def handle_post(
        %{"action" => "move_down", "name" => str},
        %SeatState{editor: editor} = flashes,
        assigns,
        _token
      ) do
    # update text in the editor
    {%{flashes | editor: MultiMd.move_down(editor, try_parse_integer(str))}, assigns}
  end

  defp try_parse_integer(nil), do: nil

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

  defp maybe_open_editor(%SeatState{focus_cursor: nil} = flashes) do
    %{flashes | editor: %MultiMd{}, edit_cursor: nil}
  end

  defp maybe_open_editor(flashes), do: flashes

  defp setup_cursor(%SeatState{user: user} = flashes, nil, messages) do
    case last_message(user, messages) do
      nil -> %{flashes | focus_cursor: nil, body: nil, html: nil}
      %Message{id: id} -> setup_cursor(flashes, id)
    end
  end

  defp setup_cursor(%SeatState{user: user} = flashes, cursor, messages) do
    with %Message{id: id} = message <- Map.get(messages, cursor),
         true <- Messages.visible?(message, user) do
      setup_cursor(flashes, id)
    else
      _ -> setup_cursor(flashes, nil, messages)
    end
  end

  defp setup_cursor(flashes, id) do
    %Message{body: body} = Messages.get_message!(id)
    %{flashes | focus_cursor: id, body: body, html: MultiMd.text_to_html(body)}
  end

  defp last_message(user, messages) do
    keys = messages |> Map.keys() |> Enum.sort(:desc)

    Enum.find_value(keys, nil, fn cursor ->
      message = Map.get(messages, cursor)
      if Messages.visible?(message, user), do: message, else: nil
    end)
  end

  defp do_delete_draft(%SeatState{edit_cursor: nil} = flashes, assigns) do
    {:ok, %{flashes | editor: nil}, assigns}
  end

  defp do_delete_draft(
         %SeatState{edit_cursor: cursor, user: user} = flashes,
         %TheaterState{messages: messages} = assigns
       ) do
    case Messages.delete_draft(Map.get(messages, cursor), user) do
      {:ok, _message} ->
        {:ok, %{flashes | editor: nil, edit_cursor: nil},
         %{assigns | messages: Map.delete(messages, cursor)}}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  defp do_save_draft(
         %SeatState{user: user, editor: editor, edit_cursor: nil} = flashes,
         %TheaterState{peer: peer, messages: messages} = assigns
       ) do
    case Messages.create_draft(MultiMd.to_text(editor), user, peer) do
      {:ok, %Message{id: id} = message} ->
        {:ok, %{flashes | edit_cursor: id}, %{assigns | messages: Map.put(messages, id, message)}}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  defp do_save_draft(
         %SeatState{user: user, editor: editor, edit_cursor: cursor} = flashes,
         %TheaterState{messages: messages} = assigns
       ) do
    case Messages.update_draft(Map.get(messages, cursor), user, MultiMd.to_text(editor)) do
      {:ok, message} ->
        {:ok, flashes, %{assigns | messages: Map.put(messages, cursor, message)}}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  defp do_send_draft(
         %SeatState{user: user, editor: editor, edit_cursor: cursor} = flashes,
         %TheaterState{messages: messages} = assigns
       ) do
    case Messages.send_draft(Map.get(messages, cursor), user) do
      {:ok, message} ->
        {:ok,
         %{
           flashes
           | editor: nil,
             edit_cursor: nil,
             focus_cursor: cursor,
             body: MultiMd.to_text(editor),
             html: MultiMd.to_html(editor)
         }, %{assigns | messages: Map.put(messages, cursor, message)}}

      {:error, reason} ->
        {:error, %{flashes | flash_error: inspect(reason)}, assigns}
    end
  end

  @impl true
  def render(%{
        peer: peer,
        user: user,
        focus_cursor: cursor,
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
