defmodule MjwWeb.Compose.TheaterState do
  defstruct message: nil,
            status: :open
end

defmodule MjwWeb.Compose.SeatState do
  defstruct user: nil,
            # :edit or :preview
            mode: :edit,
            flash_info: nil,
            flash_error: nil,
            html: nil
end

defmodule MjwWeb.Compose do
  @moduledoc """
  I am the callback module for the compose theater
  """

  use MjwWeb, :theater
  alias MjwWeb.{Ids, Conversation}
  alias MjwWeb.Compose.{TheaterState, SeatState}
  alias MjwWeb.Components.{App, Compose}
  alias Mjw.{Messages, Defaults}
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User

  require Logger
  @idle_timeout 10_000

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def boot(message) do
    key = :crypto.strong_rand_bytes(Defaults.remember_key_length())
    path = ~p"/compose/#{Base.url_encode64(key)}"

    case start_me(path, message) do
      {:ok, _pid} -> {:ok, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def init_assigns(message) do
    if Messages.editable?(message) do
      {:ok, %TheaterState{message: message}}
    else
      {:error, :forbidden}
    end
  end

  @impl true
  def init_flashes(
        %TheaterState{message: %Message{user_id: nil}},
        _params,
        %{user: %User{id: 1}},
        _token
      ) do
    # the superuser cannot adopt messages
    {:error, :unauthroized}
  end

  @impl true
  def init_flashes(_assigns, _params, %{user: %User{id: 1} = user}, _token) do
    # the superuser can edit any messages that are already adopted
    {:ok, %SeatState{user: user}}
  end

  @impl true
  def init_flashes(
        %TheaterState{message: %Message{user_id: nil} = message},
        _params,
        %{user: user},
        _token
      ) do
    # any user can adopt message not assigned to a user
    case init_mode(message) do
      :edit -> {:ok, %SeatState{user: user}}
      :preview -> {:ok, preview_mode(%SeatState{user: user}, message)}
    end
  end

  @impl true
  def init_flashes(
        %TheaterState{message: %Message{user_id: user_id}},
        _params,
        %{user: %User{id: user_id} = user},
        _token
      ) do
    # regular user can edit their own message
    {:ok, %SeatState{user: user}}
  end

  @impl true
  def init_flashes(_theater, _params, _session, _token), do: {:error, :unauthorized}

  @impl true
  def timeout(%TheaterState{status: :open}), do: Theater.default_timeout()

  @impl true
  def timeout(_), do: @idle_timeout

  @impl true
  def handle_post(
        %{
          "action" => "preview",
          "subject" => subject,
          "body" => body
        },
        flashes,
        %TheaterState{message: message} = assigns,
        _token
      ) do
    case do_save(flashes, assigns, subject, body) do
      {:ok, flashes, assigns} -> {preview_mode(flashes, message), assigns}
      {:error, flashes, assigns} -> {flashes, assigns}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "delete"},
        flashes,
        %TheaterState{message: %Message{id: nil}} = assigns,
        _token
      ) do
    {
      %{flashes | flash_info: gettext("Draft deleted")},
      %{assigns | status: :closed}
    }
  end

  @impl true
  def handle_post(%{"action" => "delete"}, flashes, assigns, _token) do
    case do_delete(flashes, assigns) do
      {:ok, flashes, assigns} ->
        {
          %{flashes | flash_info: gettext("Draft deleted")},
          %{assigns | status: :closed}
        }

      {:error, flashes, assigns} ->
        {flashes, assigns}
    end
  end

  @impl true
  def handle_post(%{"action" => "edit"}, flashes, assigns, _token) do
    {%{flashes | mode: :edit}, assigns}
  end

  @impl true
  def handle_post(%{"action" => "post"}, flashes, assigns, _token) do
    with {:ok, flashes, assigns} <- do_save(flashes, assigns),
         {:ok, flashes, assigns} <- do_post(flashes, assigns) do
      {
        %{flashes | flash_info: gettext("Message sent")},
        %{assigns | status: :closed}
      }
    else
      {:error, flashes, assigns} -> {flashes, assigns}
    end
  end

  defp init_mode(%Message{external_id: nil}), do: :edit
  defp init_mode(_), do: :preview

  defp preview_mode(%SeatState{} = state, %Message{body: body}) do
    case Messages.preview_body(body) do
      {:ok, html} -> %{state | html: html, mode: :preview}
      _ -> %{state | flash_error: dgettext("error", "Illegal Markdown syntax"), mode: :edit}
    end
  end

  defp do_post(%SeatState{user: user} = flashes, %TheaterState{message: message} = assigns) do
    message
    |> Messages.post_message(user)
    |> handle_message_error(flashes, assigns)
  end

  defp do_save(
         %SeatState{user: user} = flashes,
         %TheaterState{message: %Message{id: nil} = message} = assigns
       ) do
    message
    |> Messages.create_draft(user)
    |> handle_message_error(flashes, assigns)
  end

  defp do_save(flashes, assigns) do
    {:ok, flashes, assigns}
  end

  defp do_save(
         %SeatState{user: user} = flashes,
         %TheaterState{message: %Message{id: nil} = message} = assigns,
         subject,
         body
       ) do
    %{message | subject: subject, body: body}
    |> Messages.create_draft(user)
    |> handle_message_error(flashes, assigns)
  end

  defp do_save(flashes, %TheaterState{message: message} = assigns, subject, body) do
    message
    |> Messages.update_draft(%{subject: subject, body: body})
    |> handle_message_error(flashes, assigns)
  end

  defp do_save(flashes, assigns, _subject, _body) do
    {:error, %{flashes | flash_error: dgettext("error", "Not authorized")}, assigns}
  end

  defp do_delete(%SeatState{user: user} = flashes, %TheaterState{message: message} = assigns) do
    message
    |> Messages.delete_draft(user)
    |> handle_message_error(flashes, assigns)
  end

  defp handle_message_error({:ok, message}, flashes, assigns) do
    {:ok, flashes, %{assigns | message: message}}
  end

  defp handle_message_error({:error, :forbidden}, flashes, assigns) do
    {:error, %{flashes | flash_error: dgettext("error", "Not authorized")}, assigns}
  end

  defp handle_message_error({:error, reason}, flashes, assigns) do
    {:error, %{flashes | flash_error: inspect(reason)}, assigns}
  end

  @impl true
  def pre_render(
        %SeatState{user: %User{id: 1}},
        %TheaterState{message: %Message{user_id: user_id}, status: :closed}
      ) do
    case Conversation.boot(user_id) do
      {:ok, path} -> {:redirect, path}
      error -> error
    end
  end

  @impl true
  def pre_render(
        %SeatState{user: %User{id: user_id}},
        %TheaterState{status: :closed}
      ) do
    case Conversation.boot(user_id) do
      {:ok, path} -> {:redirect, path}
      error -> error
    end
  end

  @impl true
  def pre_render(_flashes, _assigns), do: :ok

  @impl true
  def render(%{
        user: user,
        target_user: target,
        message: message,
        flash_info: info,
        flash_error: error,
        mode: mode,
        html: html
      }) do
    %{
      "_title" => title(mode),
      Ids.flash_info_div() => App.flash(:info, info),
      Ids.flash_error_div() => App.flash(:error, error),
      Ids.inner_content() => page_content(mode, message, user, target, html)
    }
  end

  defp title(:preview), do: gettext("Previewing")
  defp title(:edit), do: gettext("Editing")

  defp page_content(:edit, message, user, target, _html) do
    Compose.edit_page(message, user, target)
  end

  defp page_content(:preview, message, user, target, html) do
    Compose.preview_page(message, user, target, html)
  end
end
