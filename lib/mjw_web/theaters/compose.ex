defmodule MjwWeb.Compose.TheaterState do
  defstruct message: nil,
            source_user: nil,
            target_user: nil,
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
  alias Mjw.{Accounts, Messages, Defaults}
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User

  require Logger
  @idle_timeout 10_000

  @impl true
  def boot(message) do
    key = :crypto.strong_rand_bytes(Defaults.remember_key_length())
    path = ~p"/compose/#{Base.url_encode64(key)}"

    case Theater.start(__MODULE__, path, message) do
      {:ok, _pid} -> {:ok, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def init(message) do
    case Accounts.get_user(1) do
      nil -> {:error, :forbidden}
      user -> {:ok, %TheaterState{message: message, target_user: user}}
    end
  end

  @impl true
  def init_flashes(
        %TheaterState{message: message},
        _params,
        %{user: user},
        _token
      ) do
    case init_mode(message) do
      :edit -> {:ok, %SeatState{user: user}}
      :preview -> {:ok, preview_mode(%SeatState{user: user}, message)}
    end
  end

  @impl true
  def init_flashes(_theater, _params, _session, _token), do: {:error, :unauthorized}

  @impl true
  def timeout(%TheaterState{status: :open}), do: @theater_timeout

  @impl true
  def timeout(_), do: @idle_timeout

  defp maybe_redirect({:ok, path}), do: {:redirect, path}
  defp maybe_redirect(ret), do: ret

  @impl true
  def dispatch(_params, %SeatState{user: %User{id: user_id}}, %TheaterState{status: :closed}) do
    user_id |> Conversation.boot() |> maybe_redirect()
  end

  @impl true
  def dispatch(_params, _flashes, _assigns), do: :ok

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
         %TheaterState{source_user: nil, message: %Message{id: nil} = message} = assigns
       ) do
    message
    |> Messages.create_draft(user)
    |> handle_message_error(flashes, %{assigns | source_user: user})
  end

  defp do_save(
         %SeatState{user: %User{id: user_id}} = flashes,
         %TheaterState{source_user: %User{id: user_id}} = assigns
       ) do
    {:ok, flashes, assigns}
  end

  defp do_save(flashes, assigns) do
    {:error, %{flashes | flash_error: dgettext("error", "Not authorized")}, assigns}
  end

  defp do_save(
         %SeatState{user: user} = flashes,
         %TheaterState{source_user: nil, message: %Message{id: nil} = message} = assigns,
         subject,
         body
       ) do
    %{message | subject: subject, body: body}
    |> Messages.create_draft(user)
    |> handle_message_error(flashes, %{assigns | source_user: user})
  end

  defp do_save(
         %SeatState{user: %User{id: user_id}} = flashes,
         %TheaterState{source_user: %User{id: user_id}, message: message} = assigns,
         subject,
         body
       ) do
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
      Ids.header_toolbar() => {:a, "\u{1F527}", href: ~p"/config", class: "button"},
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
