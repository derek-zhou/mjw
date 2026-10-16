defmodule Mjw.Messages do
  @moduledoc """
  I am the message comtext
  """

  alias Mjw.{Defaults, Parser, Repo}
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
  @mailed 1

  @doc """
  """
  def last_conversation_id() do
    user_id =
      from(m in Message, select: m.user_id)
      |> where([m], m.status != @draft or m.type != @local_from_peer)
      |> order_by([m], desc: m.id)
      |> limit(1)
      |> Repo.one()

    # fallback to 1
    user_id || 1
  end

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
  Gets a single message, preload the user field
  """
  def get_message_with_user(id) do
    from(m in Message, preload: [:user])
    |> where([m], m.id == ^id)
    |> Repo.one()
  end

  @doc """
  return if the message is editable
  """
  def editable?(%Message{status: @mailed}), do: false
  def editable?(_), do: true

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
      user: original.user,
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
  def create_draft(%Message{user: user} = m, %User{id: 1}) do
    ref = get_ref(m.refer, nil)
    ref_id = ref && ref.id

    cond do
      user.fed_mail == nil -> new_draft(m, @local_from_me, ref_id, user)
      true -> new_draft(m, @remote_from_me, ref_id, user)
    end
  end

  def create_draft(%Message{user: nil} = m, %User{id: user_id} = user) do
    # sanitize ref
    ref = get_ref(m.refer, user_id)
    ref_id = ref && ref.id

    cond do
      m.external_id == nil -> new_draft(m, @local_from_peer, ref_id, user)
      true -> new_draft(m, @remote_from_peer, ref_id, user)
    end
  end

  defp new_draft(m, type, ref_id, user) do
    changeset =
      Message.changeset(
        %{m | user: nil},
        %{
          type: type,
          user_id: user.id,
          refer: ref_id,
          status: @draft
        }
      )

    case Repo.insert(changeset, returning: true) do
      {:error, changeset} -> {:error, changeset}
      {:ok, message} -> {:ok, %{message | user: user}}
    end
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
    Repo.delete(m)
  end

  def delete_draft(%Message{type: @remote_from_me, status: @draft} = m, %User{id: 1}) do
    Repo.delete(m)
  end

  def delete_draft(
        %Message{type: @local_from_peer, status: @draft, user_id: user_id} = m,
        %User{id: user_id}
      ) do
    Repo.delete(m)
  end

  def delete_draft(_m, _user), do: {:error, :forbidden}

  @doc ~S"""
  update a draft in the database
  """
  def update_draft(
        %Message{type: @local_from_me, status: @draft} = m,
        %User{id: 1},
        subject,
        body
      ) do
    m
    |> Message.changeset(%{subject: subject, body: body})
    |> Repo.update()
  end

  def update_draft(
        %Message{type: @remote_from_me, status: @draft} = m,
        %User{id: 1},
        subject,
        body
      ) do
    m
    |> Message.changeset(%{subject: subject, body: body})
    |> Repo.update()
  end

  def update_draft(
        %Message{type: @local_from_me, status: @draft, user_id: user_id} = m,
        %User{id: user_id},
        subject,
        body
      ) do
    m
    |> Message.changeset(%{subject: subject, body: body})
    |> Repo.update()
  end

  def update_draft(_m, _user, _subject, _body), do: {:error, :forbidden}

  @doc ~S"""
  post a message
  """
  def post_message(%Message{type: @local_from_me, status: @draft} = m, %User{id: 1}) do
    m
    |> Message.changeset(%{status: @mailed})
    |> Repo.update()
  end

  def post_message(%Message{type: @remote_from_me, status: @draft} = m, %User{id: 1}) do
    # FIXME: remote posting is disabled for now
    m
    |> Message.changeset(%{status: @mailed})
    |> Repo.update()
  end

  def post_message(
        %Message{type: @local_from_peer, user_id: user_id, status: @draft} = m,
        %User{id: user_id}
      ) do
    m
    |> Message.changeset(%{status: @mailed})
    |> Repo.update()
  end

  def post_message(
        %Message{type: @remote_from_peer, user_id: user_id, status: @draft} = m,
        %User{id: user_id}
      ) do
    m
    |> Message.changeset(%{status: @mailed})
    |> Repo.update()
  end

  def post_message(_m, _user), do: {:error, :forbidden}

  @doc """
  move all messages under one user to another user
  """
  def move_messages(from, to) do
    Message
    |> where([l], l.user_id == ^from)
    |> Repo.update_all(set: [user_id: to])
  end

  def message_status(%Message{status: @draft}), do: :draft
  def message_status(%Message{status: @mailed}), do: :mailed

  def from_me?(%Message{type: @local_from_me}), do: true
  def from_me?(%Message{type: @remote_from_me}), do: true
  def from_me?(_), do: false

  defp get_ref(nil, _user_id), do: nil
  defp get_ref(message_id, nil) when is_integer(message_id), do: Repo.get(Message, message_id)

  defp get_ref(message_id, user_id) when is_integer(message_id) do
    case Repo.get(Message, message_id) do
      %Message{user_id: nil} = message ->
        # adopt this message into conversation
        message
        |> Message.changeset(user_id: user_id)
        |> Repo.update!()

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
end
