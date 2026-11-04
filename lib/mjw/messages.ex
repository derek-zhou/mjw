defmodule Mjw.Messages do
  @moduledoc """
  I am the message comtext
  """

  alias Mjw.{Parser, Repo}
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User
  import Ecto.Query

  # the message type in database
  @from_me 0
  @from_peer 1

  # the message status in the database
  @draft 0
  @mailed 1

  @doc """
  """
  def last_conversation_id() do
    user_id =
      from(m in Message, select: m.user_id)
      |> where([m], m.status != @draft or m.type != @from_peer)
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
  Gets a single message.
  """
  def get_message(id), do: Repo.get(Message, id)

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
        :type,
        :status,
        :updated_at,
        :inserted_at
      ]
    )
    |> where([m], m.user_id == ^c_id)
    |> Repo.all()
    |> Enum.map(&{&1.id, &1})
    |> Map.new()
  end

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
  create a draft on behalf of user
  """
  def create_draft(%Message{user_id: user_id} = m, %User{id: 1}) do
    new_draft(m, @from_me, user_id)
  end

  def create_draft(%Message{user_id: nil} = m, %User{id: user_id}) do
    new_draft(m, @from_peer, user_id)
  end

  defp new_draft(m, type, user_id) do
    m
    |> Message.changeset(%{type: type, user_id: user_id, status: @draft})
    |> Repo.insert(returning: true)
  end

  @doc ~S"""
  delete a draft in the database
  """
  def delete_draft(%Message{type: @from_me, status: @draft} = m, %User{id: 1}) do
    Repo.delete(m)
  end

  def delete_draft(
        %Message{type: @from_peer, status: @draft, user_id: user_id} = m,
        %User{id: user_id}
      ) do
    Repo.delete(m)
  end

  def delete_draft(_m, _user), do: {:error, :forbidden}

  @doc ~S"""
  update a draft in the database
  """
  def update_draft(
        %Message{type: @from_me, status: @draft} = m,
        %User{id: 1},
        body
      ) do
    m
    |> Message.changeset(%{body: body})
    |> Repo.update()
  end

  def update_draft(
        %Message{type: @from_me, status: @draft, user_id: user_id} = m,
        %User{id: user_id},
        body
      ) do
    m
    |> Message.changeset(%{body: body})
    |> Repo.update()
  end

  def update_draft(_m, _user, _body), do: {:error, :forbidden}

  @doc ~S"""
  post a message
  """
  def post_message(%Message{type: @from_me, status: @draft} = m, %User{id: 1}) do
    m
    |> Message.changeset(%{status: @mailed})
    |> Repo.update()
  end

  def post_message(
        %Message{type: @from_peer, user_id: user_id, status: @draft} = m,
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

  def from_me?(%Message{type: @from_me}), do: true
  def from_me?(_), do: false

  defp parse(str) do
    try do
      {_, res} = str |> String.trim() |> Parser.parse()
      res.ast
    rescue
      _ -> :error
    end
  end
end
