defmodule Mjw.Messages do
  @moduledoc """
  I am the message comtext
  """

  alias Mjw.Repo
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User
  import Ecto.Query

  # the message type in database
  @from_me 0
  @from_peer 1
  # a profile is a unique kind of message, and it is the portrait of the guest from the host
  @profile 2

  # the message status in the database
  @draft 0
  @mailed 1

  @doc """
  list all conversations, order by last host visible message updated timestamp
  """
  def list_conversations() do
    from(m in Message, select: m.user_id)
    |> where([m], m.status != @draft or m.type != @from_peer)
    |> group_by([m], m.user_id)
    |> order_by([m], desc: fragment("max(?)", m.updated_at))
    |> Repo.all()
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
  return true if this message is visible by the user
  """
  def visible?(%Message{status: @mailed}, %User{id: 1}), do: true
  def visible?(%Message{status: @mailed, user_id: user_id}, %User{id: user_id}), do: true
  def visible?(%Message{status: @mailed}, _user), do: false
  def visible?(%Message{type: @from_me}, %User{id: 1}), do: true
  def visible?(%Message{type: @from_peer, user_id: user_id}, %User{id: user_id}), do: true
  def visible?(_message, _user), do: false

  @doc """
  return true if the message is editable by the user
  """
  def editable?(%Message{status: @mailed}, _user), do: false
  def editable?(%Message{type: @from_me}, %User{id: 1}), do: true
  def editable?(%Message{type: @from_peer, user_id: user_id}, %User{id: user_id}), do: true
  def editable?(_message, _user), do: false

  @doc """
  return all messages within the conversation, omit only body
  """
  def all_messages_from(%User{id: c_id}) do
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
  create a draft on behalf of user
  """
  def create_draft(body, %User{id: 1}, %User{id: user_id}) do
    new_draft(body, @from_me, user_id)
  end

  def create_draft(body, %User{id: user_id}, %User{id: user_id}) do
    new_draft(body, @from_peer, user_id)
  end

  def create_draft(_body, _user, _peer), do: {:error, :unauthorized}

  defp new_draft(body, type, user_id) do
    %Message{}
    |> Message.changeset(%{type: type, user_id: user_id, status: @draft, body: body})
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
        %Message{type: @profile} = m,
        %User{id: 1},
        body
      ) do
    m
    |> Message.changeset(%{body: body})
    |> Repo.update()
  end

  def update_draft(
        %Message{type: @from_peer, status: @draft, user_id: user_id} = m,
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
  def send_draft(%Message{type: @from_me, status: @draft} = m, %User{id: 1}) do
    m
    |> Message.changeset(%{status: @mailed})
    |> Repo.update()
  end

  def send_draft(
        %Message{type: @from_peer, user_id: user_id, status: @draft} = m,
        %User{id: user_id}
      ) do
    m
    |> Message.changeset(%{status: @mailed})
    |> Repo.update()
  end

  def send_draft(_m, _user), do: {:error, :forbidden}

  @doc ~S"""
  return the pofile of one guest, create a empty one if none is found
  """
  def get_profile(%User{id: user_id}) do
    case find_profile(user_id) do
      nil -> new_profile(user_id)
      profile -> profile
    end
  end

  defp find_profile(user_id) do
    from(m in Message)
    |> where([m], m.user_id == ^user_id and m.type == @profile)
    |> Repo.one()
  end

  defp new_profile(user_id) do
    {:ok, m} =
      %Message{}
      |> Message.changeset(%{type: @profile, user_id: user_id, status: @draft, body: ""})
      |> Repo.insert(returning: true)

    m
  end

  @doc """
  move all messages under one user to another user. Profile is not moved
  """
  def move_messages(from, to) do
    Message
    |> where([l], l.user_id == ^from and l.type != @profile)
    |> Repo.update_all(set: [user_id: to])
  end

  def message_status(%Message{status: @draft}), do: :draft
  def message_status(%Message{status: @mailed}), do: :mailed

  def from_me?(%Message{type: @from_me}), do: true
  def from_me?(_), do: false

  def is_profile?(%Message{type: @profile}), do: true
  def is_profile?(_), do: false
end
