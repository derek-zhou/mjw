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
      {:ok, flash_info(gettext("draft deleted")), []}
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
         {:ok, _m} <- Messages.update_draft(m, %{subject: subject, body: body}, user) do
      {:ok, flash_info(gettext("draft saved")), []}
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
          "subject" => subject,
          "body" => body,
          "message-id" => id_str
        },
        _path_info,
        %{user: %User{id: 1} = user}
      ) do
    # if there is message-id (load from draft, use it to derive everything
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id),
         {:ok, m} <- Messages.update_draft(m, %{subject: subject, body: body}, user) do
      case Messages.send_message(m) do
        {:ok, _message} -> {:ok, flash_info(gettext("message sent")), []}
        {:redirect, url} -> {:redirect, url, []}
        {:error, reason} -> {:ok, flash_error(reason), []}
      end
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
          "action" => "post",
          "subject" => subject,
          "body" => body,
          "in-reply-to" => irt
        },
        _path_info,
        %{user: %User{id: 1} = user}
      ) do
    # try to derive everything from irt
    m = %Message{subject: subject, body: body, refer: irt}

    case Messages.create_draft(m, user) do
      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      {:ok, m} ->
        case Messages.send_message(m) do
          {:ok, _message} -> {:ok, flash_info(gettext("message sent")), []}
          {:redirect, url} -> {:redirect, url, []}
          {:error, reason} -> {:ok, flash_error(reason), []}
        end
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "subject" => subject,
          "body" => body,
          "to" => to
        },
        _path_info,
        %{user: %User{id: 1} = user}
      )
      when is_integer(to) do
    m = %Message{subject: subject, body: body}

    case Messages.create_draft(m, user) do
      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      {:ok, m} ->
        case Accounts.get_user(to) do
          nil ->
            {:ok, flash_error(dgettext("error", "No recipients")), []}

          peer ->
            case Messages.send_message(m, peer) do
              {:ok, _message} -> {:ok, flash_info(gettext("message sent")), []}
              {:redirect, url} -> {:redirect, url, []}
              {:error, reason} -> {:ok, flash_error(reason), []}
            end
        end
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "subject" => subject,
          "body" => body,
          "to" => to
        },
        _path_info,
        %{user: %User{id: 1} = user}
      )
      when is_binary(to) do
    m = %Message{subject: subject, body: body}

    case Messages.create_draft(m, user) do
      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      {:ok, m} ->
        case Messages.send_message(m, to) do
          {:ok, _message} -> {:ok, flash_info(gettext("message sent")), []}
          {:redirect, url} -> {:redirect, url, []}
          {:error, reason} -> {:ok, flash_error(reason), []}
        end
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "subject" => subject,
          "body" => body,
          "message-id" => id_str
        },
        _path_info,
        %{user: user}
      ) do
    # if there is message-id (load from draft, use it to derive everything
    with {m_id, ""} <- Integer.parse(id_str),
         m when m != nil <- Messages.get_message(m_id),
         {:ok, m} <- Messages.update_draft(m, %{subject: subject, body: body}, user),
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

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "subject" => subject,
          "body" => body
        } = params,
        _path_info,
        %{user: user}
      ) do
    m = %Message{subject: subject, body: body, refer: params["in-reply-to"]}

    with {:ok, m} <- Messages.create_draft(m, user),
         {:ok, m} <- Messages.update_draft(m, %{subject: subject, body: body}, user),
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

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "subject" => subject,
          "body" => body
        } = params,
        _path_info,
        _session
      ) do
    user = Accounts.create_user!()
    m = %Message{subject: subject, body: body, refer: params["in-reply-to"]}

    with {:ok, m} <- Messages.create_draft(m, user),
         {:ok, m} <- Messages.update_draft(m, %{subject: subject, body: body}, user),
         {:ok, _message} <- Messages.post_message(m, user) do
      {:ok, flash_info(gettext("message posted")), [user: user]}
    else
      {:error, :forbidden} ->
        {:ok, flash_error(dgettext("error", "Not authorized")), user: user}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), user: user}

      e ->
        {:ok, flash_error(inspect(e)), user: user}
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
