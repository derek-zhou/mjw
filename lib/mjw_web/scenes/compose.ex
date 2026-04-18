defmodule MjwWeb.Compose do
  @moduledoc """
  I am the callback module for the compose page
  """

  use MjwWeb, :scene
  alias MjwWeb.Ids
  alias Mjw.{Accounts, Messages}
  alias Mjw.Accounts.User

  defstruct template: nil,
            user: nil,
            message: nil,
            flash_error: nil,
            flash_info: nil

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
          "action" => "post",
          "subject" => subject,
          "body" => body,
          "to" => to,
          "in-reply-to" => irt
        },
        _path_info,
        %{user: %User{id: 1}}
      ) do
    m = %{subject: subject, body: body, in_reply_to: irt}

    if is_integer(to) do
      case Accounts.get_user(to) do
        nil ->
          {:ok, flash_error(dgettext("errors", "unknown recipient")), []}

        peer ->
          case Messages.send_message(m, peer) do
            {:ok, _message} -> {:ok, flash_info(gettext("message sent")), []}
            {:redirect, url} -> {:redirect, url, []}
            {:error, reason} -> {:ok, flash_error(reason), []}
          end
      end
    else
      case Messages.send_message(m, to) do
        {:redirect, url} -> {:redirect, url, []}
        {:error, reason} -> {:ok, flash_error(reason), []}
      end
    end
  end

  @impl true
  def handle_post(
        %{"action" => "post", "subject" => subject, "body" => body} = params,
        _path_info,
        %{user: user}
      ) do
    do_post(subject, body, params["in-reply-to"], user)
  end

  @impl true
  def handle_post(
        %{"action" => "post", "subject" => subject, "body" => body} = params,
        _path_info,
        _session
      ) do
    user = Accounts.create_user!()
    do_post(subject, body, params["in-reply-to"], user)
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

  defp do_post(subject, body, irt, user) do
    m = %{subject: subject, body: body, in_reply_to: irt, external_id: nil}

    case Messages.post_message(m, user) do
      {:ok, _message} ->
        {:ok, flash_info(gettext("message posted")), []}

      {:error, reason} ->
        {:ok, flash_error(reason), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end
end
