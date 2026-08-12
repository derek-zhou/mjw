defmodule Mjw.Messages do
  @moduledoc """
  I am the message comtext
  """

  alias Mjw.{Defaults, Parser, Repo, Accounts}
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User
  import Ecto.Query

  # the message type in database
  @local_from_me 0
  @remote_from_me 1
  @local_from_peer 2
  @remote_from_peer 3

  # the message status in the database
  @draft 0
  @unread 1
  @read 2
  @replied 3

  @doc """
  Gets a single message.

  Raises `Ecto.NoResultsError` if the Message does not exist.

  ## Examples

      iex> get_message!(123)
      %Message{}

      iex> get_message!(456)
      ** (Ecto.NoResultsError)

  """
  def get_message!(id), do: Repo.get!(Message, id)

  @doc """
  return all messages within the conversation, omit only body
  """
  def all_messages_from(c_id) do
    from(m in Message,
      select: [
        :id,
        :user_id,
        :refer,
        :type,
        :external_id,
        :status,
        :subject,
        :updated_at,
        :inserted_at
      ]
    )
    |> where([m], m.user_id == ^c_id)
    |> Repo.all()
    |> Enum.map(&{&1.id, &1})
    |> Map.new()
  end

  @doc """
  Gets a single message.
  """
  def get_message(id), do: Repo.get(Message, id)

  @doc ~S"""
  preview a message body in html
  """
  def preview_body(text) do
    case parse(text) do
      :error -> {:error, :markdown_syntax}
      ast -> {:ok, XmlBuilder.generate(ast, format: :none, empty: :squeezed)}
    end
  end

  @doc ~S"""
  return a unsaved draft message that is the reply of the given message
  """
  def reply_message(original) do
    %Message{
      user_id: original.user_id,
      refer: original.id,
      subject: reply_subject(original.subject),
      body: quoted_text(original.body, original.updated_at)
    }
  end

  defp reply_subject(""), do: ""

  defp reply_subject(sub) do
    case Regex.run(~r/^re:\s*(.*)/i, sub) do
      nil -> "Re: " <> sub
      [_, ""] -> ""
      [_, str] -> "Re: " <> str
    end
  end

  def quoted_text(text, date) do
    date = DateTime.from_naive!(date, "Etc/UTC")

    IO.chardata_to_string([
      "On #{date}, you wrote:\n",
      text
      |> String.split(~r/\n/)
      |> Enum.map(fn str -> "> #{str}\n" end)
    ])
  end

  @doc ~S"""
  create a draft on behalf of user
  """
  def create_draft(%Message{} = m, %User{id: 1}) do
    ref = get_ref(m.refer, nil)
    ref_id = ref && ref.id
    user_id = m.user_id || (ref && ref.user_id)
    user = user_id && Accounts.get_user(user_id)

    cond do
      user_id == nil -> new_draft(m, @remote_from_me, ref_id, nil)
      user == nil -> new_draft(m, @remote_from_me, ref_id, nil)
      user.fed_mail == nil -> new_draft(m, @local_from_me, ref_id, user_id)
      true -> new_draft(m, @remote_from_me, ref_id, user_id)
    end
  end

  def create_draft(%Message{} = m, %User{id: user_id}) do
    # sanitize ref
    ref = get_ref(m.refer, user_id)
    ref_id = ref && ref.id

    cond do
      m.external_id == nil -> new_draft(m, @local_from_peer, ref_id, user_id)
      true -> new_draft(m, @remote_from_peer, ref_id, user_id)
    end
  end

  defp new_draft(m, type, ref_id, user_id) do
    m
    |> Message.changeset(%{
      type: type,
      user_id: user_id,
      refer: ref_id,
      status: @draft
    })
    |> Repo.insert(returning: true)
    |> notify()
  end

  @doc ~S"""
  threading a map of messages into a tree. A tree is a list of top level nodes, and each node is
  a tuple of {id, [children]}
  """
  def threading(messages) do
    {lineage, roots} = get_lineage(messages)

    roots
    |> make_tree(lineage)
    |> sort_tree(messages)
    |> collapse_tree()
  end

  defp get_lineage(messages) do
    Enum.reduce(messages, {%{}, []}, fn
      {id, %Message{refer: nil}}, {lineage, roots} ->
        {lineage, [id | roots]}

      {id, %Message{refer: refer}}, {lineage, roots} ->
        case Map.get(messages, refer) do
          nil ->
            {lineage, [id | roots]}

          _ ->
            case Map.get(lineage, refer) do
              nil -> {Map.put(lineage, refer, [id]), roots}
              list -> {Map.put(lineage, refer, [id | list]), roots}
            end
        end
    end)
  end

  defp make_tree(roots, lineage), do: Enum.map(roots, &make_tree_node(&1, lineage))

  defp make_tree_node(id, lineage) do
    case Map.fetch(lineage, id) do
      :error -> {id, []}
      {:ok, children} -> {id, make_tree(children, lineage)}
    end
  end

  defp sort_tree([], _messages), do: []

  defp sort_tree(tree, messages) do
    tree
    |> Enum.map(fn {id, children} -> {id, sort_tree(children, messages)} end)
    |> Enum.sort(fn {first, _}, {second, _} -> !NaiveDateTime.before?(first, second) end)
  end

  defp collapse_tree([head]), do: collapse_node_from(head, [])
  defp collapse_tree(list), do: Enum.map(list, &collapse_node/1)

  defp collapse_node_from({id, [head]}, list), do: collapse_node_from(head, [{id, []} | list])
  defp collapse_node_from({id, l}, list), do: Enum.reverse([{id, collapse_tree(l)} | list])

  defp collapse_node({id, list}), do: {id, collapse_tree(list)}

  @doc ~S"""
  delete a draft in the database
  """
  def delete_draft(%Message{type: @local_from_me, status: @draft} = m, %User{id: 1}) do
    m
    |> Repo.delete()
    |> notify_delete()
  end

  def delete_draft(
        %Message{type: @local_from_peer, status: @draft, user_id: user_id} = m,
        %User{id: user_id}
      ) do
    m
    |> Repo.delete()
    |> notify_delete()
  end

  def delete_draft(_m, _user), do: {:error, :forbidden}

  @doc ~S"""
  update a draft in the database
  """
  def update_draft(%Message{status: @draft} = m, changes) do
    m
    |> Message.changeset(changes)
    |> Repo.update()
    |> notify()
  end

  def update_draft(_m, _changes), do: {:error, :forbidden}

  @doc ~S"""
  if the message is unread to this user
  """
  def unread?(%Message{type: @local_from_peer, status: @unread}, %User{id: 1}), do: true
  def unread?(%Message{type: @remote_from_peer, status: @unread}, %User{id: 1}), do: true
  def unread?(%Message{type: @local_from_me, status: @unread}, %User{id: 1}), do: false
  def unread?(%Message{type: @remote_from_me, status: @unread}, %User{id: 1}), do: false
  def unread?(%Message{type: @local_from_me, status: @unread}, _user), do: true
  def unread?(%Message{type: @remote_from_me, status: @unread}, _uesr), do: true
  def unread?(_m, _uesr), do: false

  @doc ~S"""
  mark the given message as read, do not notify
  """
  def mark_read(%Message{type: @local_from_peer, status: @unread} = m, %User{id: 1}) do
    mark_read(m)
  end

  def mark_read(%Message{type: @remote_from_peer, status: @unread} = m, %User{id: 1}) do
    mark_read(m)
  end

  def mark_read(%Message{type: @local_from_me, status: @unread} = m, %User{id: 1}), do: m
  def mark_read(%Message{type: @remote_from_me, status: @unread} = m, %User{id: 1}), do: m

  def mark_read(%Message{type: @local_from_me, status: @unread} = m, _user) do
    mark_read(m)
  end

  def mark_read(%Message{type: @remote_from_me, status: @unread} = m, _user) do
    mark_read(m)
  end

  def mark_read(m, _user), do: m

  defp mark_read(m) do
    m
    |> Message.changeset(%{status: :read})
    |> Repo.update()
  end

  @doc ~S"""
  post a message from a user to the owner
  """
  def post_message(%Message{type: @local_from_peer, status: @draft, user_id: user_id} = m, %User{
        id: user_id
      })
      when user_id != 1 do
    m
    |> Message.changeset(%{status: @unread})
    |> Repo.update()
    |> notify()
  end

  def post_message(%Message{type: @remote_from_peer, status: @draft, user_id: user_id} = m, %User{
        id: user_id
      })
      when user_id != 1 do
    m
    |> Message.changeset(%{status: @unread})
    |> Repo.update()
    |> notify()
  end

  def post_message(_message, _user), do: {:error, :forbidden}

  @doc ~S"""
  send a message to the peer
  """
  def send_message(%Message{type: @local_from_me, status: @draft} = m, %User{
        id: user_id,
        fed_mail: nil
      }) do
    m
    |> Message.changeset(%{user_id: user_id, status: @read})
    |> Repo.update()
    |> notify()
  end

  def send_message(%Message{type: @local_from_me, status: @draft} = m, %User{
        id: user_id,
        fed_mail: fed_mail
      }) do
    case remote_post(m, fed_mail) do
      {:redirect, url} ->
        m
        |> Message.changeset(%{user_id: user_id, type: @remote_from_me, status: @read})
        |> Repo.update!()
        |> notify()

        {:redirect, url}

      ret ->
        ret
    end
  end

  def send_message(%Message{type: @local_from_me, status: @draft} = m, fed_mail)
      when is_binary(fed_mail) do
    case remote_post(m, fed_mail) do
      {:redirect, url} ->
        m
        |> Message.changeset(%{type: @remote_from_me, status: @read})
        |> Repo.update!()
        |> notify()

        {:redirect, url}

      ret ->
        ret
    end
  end

  def send_message(_m, _to), do: {:error, :forbidden}

  @doc ~S"""
  send a message to the peer as captured in the user_id field
  """
  def send_message(%Message{user_id: nil}), do: {:error, :bad_request}

  def send_message(%Message{type: @local_from_me, status: @draft, user_id: user_id} = m) do
    case Accounts.get_user(user_id) do
      nil ->
        {:error, :bad_request}

      %User{fed_mail: nil} ->
        m
        |> Message.changeset(%{status: @read})
        |> Repo.update()
        |> notify()

      %User{fed_mail: fed_mail} ->
        case remote_post(m, fed_mail) do
          {:redirect, url} ->
            m
            |> Message.changeset(%{type: @remote_from_me, status: @read})
            |> Repo.update!()
            |> notify()

            {:redirect, url}

          ret ->
            ret
        end
    end
  end

  def send_message(_m), do: {:error, :forbidden}

  def message_status(%Message{status: @draft}), do: :draft
  def message_status(%Message{status: @unread}), do: :unread
  def message_status(%Message{status: @read}), do: :read
  def message_status(%Message{status: @replied}), do: :replied

  def from_me?(%Message{type: @local_from_me}), do: true
  def from_me?(%Message{type: @remote_from_me}), do: true
  def from_me?(_), do: false

  defp remote_post(%Message{id: id, subject: subject, body: body, refer: ref}, url) do
    postfix = ".mjw@" <> Defaults.web_domain()

    multipart =
      Multipart.new()
      |> Multipart.add_part(Multipart.Part.text_field("#{id}#{postfix}", "Message-ID"))
      |> Multipart.add_part(Multipart.Part.text_field(subject, "Subject"))
      |> Multipart.add_part(Multipart.Part.text_field(body, "Body"))

    ref = ref && get_message(ref)

    multipart =
      if ref do
        Multipart.add_part(multipart, Multipart.Part.text_field(ref.external_id, "In-Reply-To"))
      else
        multipart
      end

    body = Multipart.body_binary(multipart)
    length = Multipart.content_length(multipart)

    case HTTPoison.post(
           url,
           body,
           [{"Content-Type", "multipart/form-data"}, {"Content-Lengh", to_string(length)}],
           follow_redirect: false
         ) do
      {:error, %HTTPoison.Error{reason: reason}} ->
        {:error, reason}

      {:ok, %HTTPoison.Response{status_code: 302, headers: headers}} ->
        case location(headers) do
          nil -> {:error, :bad_request}
          url -> {:redirect, url}
        end

      _ ->
        {:error, :bad_request}
    end
  end

  defp get_ref(nil, _user_id), do: nil
  defp get_ref(message_id, nil) when is_integer(message_id), do: Repo.get(Message, message_id)

  defp get_ref(message_id, user_id) when is_integer(message_id) do
    case Repo.get(Message, message_id) do
      %Message{user_id: nil} = message ->
        # adopt this message into conversation
        message
        |> Message.changeset(user_id: user_id)
        |> Repo.update!()
        |> notify()

      message ->
        message
    end
  end

  defp get_ref(str, user_id) when is_binary(str) do
    postfix = ".mjw@" <> Defaults.web_domain()

    case Integer.parse(str) do
      {message_id, ^postfix} -> get_ref(message_id, user_id)
      _ -> nil
    end
  end

  defp parse(str) do
    try do
      {_, res} = str |> String.trim() |> Parser.parse()
      res.ast
    rescue
      _ -> :error
    end
  end

  defp location(headers) do
    Enum.find_value(headers, fn {key, value} ->
      if String.downcase(key) == "location", do: value
    end)
  end

  defp notify({:error, _} = ret), do: ret
  defp notify({:ok, %Message{} = message}), do: {:ok, notify(message)}
  defp notify(%Message{user_id: nil} = message), do: message

  defp notify(%Message{user_id: c_id} = message) do
    abstract = %{message | body: nil}
    Phoenix.PubSub.broadcast(Mjw.PubSub, "conversation:#{c_id}", {:message_update, abstract})
    message
  end

  defp notify_delete({:error, _} = ret), do: ret
  defp notify_delete({:ok, %Message{} = message}), do: {:ok, notify_delete(message)}
  defp notify_delete(%Message{user_id: nil} = message), do: message

  defp notify_delete(%Message{user_id: c_id} = message) do
    abstract = %{message | body: nil}
    Phoenix.PubSub.broadcast(Mjw.PubSub, "conversation:#{c_id}", {:message_deleted, abstract})
    message
  end
end
