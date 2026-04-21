defmodule Mjw.Messages do
  @moduledoc """
  I am the message comtext
  """

  alias Mjw.{Defaults, Parser, Repo, Accounts}
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User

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
  create a draft on behalf of user
  """
  def create_draft(%Message{} = m, %User{id: 1}) do
    ref = get_ref(m.refer, nil)

    m
    |> Message.changeset(%{
      user_id: ref && ref.user_id,
      refer: ref && ref.id,
      type: @local_from_me,
      status: @draft
    })
    |> Repo.insert(returning: true)
  end

  def create_draft(%Message{} = m, %User{id: user_id}) do
    # sanitize ref
    ref = get_ref(m.refer, user_id)

    m
    |> Message.changeset(%{
      user_id: user_id,
      refer: ref && ref.id,
      type: if(m.external_id, do: @remote_from_peer, else: @local_from_peer),
      status: @draft
    })
    |> Repo.insert(returning: true)
  end

  @doc ~S"""
  delete a draft in the database
  """
  def delete_draft(%Message{type: @local_from_me, status: @draft} = m, %User{id: 1}) do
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
  def update_draft(%Message{type: @local_from_me, status: @draft} = m, changes, %User{id: 1}) do
    m
    |> Message.changeset(changes)
    |> Repo.update()
  end

  def update_draft(
        %Message{type: @local_from_peer, status: @draft, user_id: user_id} = m,
        changes,
        %User{id: user_id}
      ) do
    m
    |> Message.changeset(changes)
    |> Repo.update()
  end

  def update_draft(_m, _changes, _user), do: {:error, :forbidden}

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
  end

  def post_message(%Message{type: @remote_from_peer, status: @draft, user_id: user_id} = m, %User{
        id: user_id
      })
      when user_id != 1 do
    m
    |> Message.changeset(%{status: @unread})
    |> Repo.update()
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

      %User{fed_mail: fed_mail} ->
        case remote_post(m, fed_mail) do
          {:redirect, url} ->
            m
            |> Message.changeset(%{type: @remote_from_me, status: @read})
            |> Repo.update!()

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

      %Message{user_id: ^user_id} = message ->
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
end
