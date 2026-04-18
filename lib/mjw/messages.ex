defmodule Mjw.Messages do
  @moduledoc """
  I am the message comtext
  """

  alias Mjw.{Defaults, Parser, Repo}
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
  post a message to the owner
  """
  def post_message(m, %User{id: user_id}) do
    ref = get_ref(m.in_reply_to, user_id)

    message = %Message{
      user_id: user_id,
      refer: ref && ref.id,
      subject: m.subject,
      body: m.body,
      external_id: m.external_id,
      type: if(m.external_id, do: @remote_from_peer, else: @local_from_peer),
      status: @unread
    }

    Repo.insert(message, returning: true)
  end

  @doc ~S"""
  send a message to the peer
  """
  def send_message(m, fed_mail) when is_binary(fed_mail) do
    message = %Message{
      subject: m.subject,
      body: m.body,
      type: @remote_from_me,
      status: @read
    }

    case Repo.insert(message, returning: true) do
      {:error, reason} -> {:error, reason}
      {:ok, message} -> remote_post(message, nil, fed_mail)
    end
  end

  def send_message(m, %User{id: user_id, fed_mail: nil}) do
    ref = get_ref(m.in_reply_to, user_id)

    message = %Message{
      user_id: user_id,
      refer: ref && ref.id,
      subject: m.subject,
      body: m.body,
      type: @local_from_me,
      status: @read
    }

    Repo.insert(message, returning: true)
  end

  def send_message(m, %User{id: user_id, fed_mail: fed_mail}) do
    ref = get_ref(m.in_reply_to, user_id)

    message = %Message{
      user_id: user_id,
      refer: ref && ref.id,
      subject: m.subject,
      body: m.body,
      type: @remote_from_me,
      status: @read
    }

    case Repo.insert(message, returning: true) do
      {:error, reason} -> {:error, reason}
      {:ok, message} -> remote_post(message, ref, fed_mail)
    end
  end

  def message_status(%Message{status: @draft}), do: :draft
  def message_status(%Message{status: @unread}), do: :unread
  def message_status(%Message{status: @read}), do: :read
  def message_status(%Message{status: @replied}), do: :replied

  defp remote_post(%Message{id: id, subject: subject, body: body}, ref, url) do
    postfix = ".mjw@" <> Defaults.web_domain()

    multipart =
      Multipart.new()
      |> Multipart.add_part(Multipart.Part.text_field("#{id}#{postfix}", "Message-ID"))
      |> Multipart.add_part(Multipart.Part.text_field(subject, "Subject"))
      |> Multipart.add_part(Multipart.Part.text_field(body, "Body"))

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
