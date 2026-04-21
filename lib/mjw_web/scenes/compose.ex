defmodule MjwWeb.Compose do
  @moduledoc """
  I am the callback module for the compose page
  """

  use MjwWeb, :scene
  alias MjwWeb.Ids
  alias Mjw.{Accounts, Messages}
  alias Mjw.Accounts.User
  alias Mjw.Messages.Message

  defstruct template: nil,
            user: nil,
            message: nil,
            flash_error: nil,
            flash_info: nil

  @impl true
  def handle_load(%{"draft" => str}, _path_info, %{user: user}) do
    with {id, ""} <- Integer.parse(str),
         message when message != nil <- Messages.get_message(id) do
      {:ok, %__MODULE__{user: user, message: message}}
    else
      _ -> {:ok, %__MODULE__{user: user}}
    end
  end

  @impl true
  def handle_load(_params, _path_info, %{user: user}) do
    {:ok, %__MODULE__{user: user}}
  end

  @impl true
  def handle_load(_params, _path_info, _session) do
    {:error, :unauthorized}
  end

  @impl true
  def handle_post(
        %{
          "action" => "delete",
          "message-id" => id_str
        },
        _path_info,
        %{user: user}
      ) do
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id),
         {:ok, _m} <- Messages.delete_draft(m, user) do
      {:ok, %__MODULE__{template: :edit, message: nil}, []}
    else
      {:error, :forbidden} ->
        {:ok, flash_error(dgettext("error", "Not authorized")), []}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "edit",
          "message-id" => id_str
        },
        _path_info,
        _session
      ) do
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id) do
      {:ok, %__MODULE__{template: :edit, message: m}, []}
    else
      {:error, :forbidden} ->
        {:ok, flash_error(dgettext("error", "Not authorized")), []}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "save",
          "subject" => subject,
          "body" => body,
          "message-id" => id_str
        },
        _path_info,
        %{user: user}
      ) do
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id),
         {:ok, m} <- Messages.update_draft(m, %{subject: subject, body: body}, user) do
      {:ok, %__MODULE__{template: :preview, message: m}, []}
    else
      {:error, :forbidden} ->
        {:ok, flash_error(dgettext("error", "Not authorized")), []}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "save",
          "subject" => subject,
          "body" => body
        } = params,
        _path_info,
        %{user: user}
      ) do
    m = %Message{subject: subject, body: body, refer: params["in-reply-to"]}

    case Messages.create_draft(m, user) do
      {:error, reason} -> {:ok, flash_error(inspect(reason)), []}
      {:ok, _m} -> {:ok, flash_info(gettext("draft saved")), []}
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "save",
          "subject" => subject,
          "body" => body
        } = params,
        _path_info,
        _session
      ) do
    user = Accounts.create_user!()
    m = %Message{subject: subject, body: body, refer: params["in-reply-to"]}

    case Messages.create_draft(m, user) do
      {:error, reason} -> {:ok, flash_error(inspect(reason)), user: user}
      {:ok, _m} -> {:ok, flash_info(gettext("draft saved")), user: user}
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "message-id" => id_str,
          "to" => to
        },
        _path_info,
        %{user: %User{id: 1}}
      ) do
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id),
         {:ok, _m} <- Messages.send_message(m, to) do
      {:ok, flash_info(gettext("message sent")), []}
    else
      {:redirect, url} ->
        {:redirect, url, []}

      {:error, :forbidden} ->
        {:ok, flash_error(dgettext("error", "Not authorized")), []}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "message-id" => id_str
        },
        _path_info,
        %{user: %User{id: 1}}
      ) do
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id),
         {:ok, _m} <- Messages.send_message(m) do
      {:ok, flash_info(gettext("message sent")), []}
    else
      {:redirect, url} ->
        {:redirect, url, []}

      {:error, :forbidden} ->
        {:ok, flash_error(dgettext("error", "Not authorized")), []}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "message-id" => id_str
        },
        _path_info,
        %{user: user}
      ) do
    # if there is message-id (load from draft, use it to derive everything
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id),
         {:ok, _message} <- Messages.post_message(m, user) do
      {:ok, flash_info(gettext("message posted")), []}
    else
      {:error, :forbidden} ->
        {:ok, flash_error(dgettext("error", "Not authorized")), []}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end

  defp flash_error(message) do
    %__MODULE__{template: :flash, flash_error: message}
  end

  defp flash_info(message) do
    %__MODULE__{template: :flash, flash_info: message}
  end

  @impl true
  def render(_) do
    %{
      "_title" => gettext("Welcome, Stranger"),
      Ids.inner_content() => []
    }
  end
end
