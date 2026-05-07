defmodule MjwWeb.Compose.TheaterState do
  defstruct message: nil,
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
  alias MjwWeb.Ids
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
    {:ok, %TheaterState{message: message, target_user: Accounts.get_user(1)}}
  end

  @impl true
  def init_flashes(
        %TheaterState{message: message},
        _params,
        session,
        0
      ) do
    # only allow one seat, first come first serve
    flashes = %SeatState{user: session[:user]}

    case init_mode(message) do
      :edit -> {:ok, flashes}
      :preview -> {:ok, preview_mode(flashes, message)}
    end
  end

  @impl true
  def init_flashes(_theater, _params, _session, _seats), do: {:error, :unauthorized}

  @impl true
  def timeout(%TheaterState{status: :open}), do: @theater_timeout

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
        token
      ) do
    with {:ok, state} <- do_create_user({flashes, assigns}, token),
         {:ok, {flashes, assigns}} <- do_save(state, subject, body) do
      {preview_mode(flashes, message), assigns}
    else
      {:error, state} -> state
    end
  end

  @impl true
  def handle_post(
        %{"action" => "delete"},
        flashes,
        %TheaterState{message: %Message{id: nil}} = assigns,
        _token
      ) do
    {flashes, %{assigns | status: :closed}}
  end

  @impl true
  def handle_post(%{"action" => "delete"}, flashes, assigns, token) do
    with {:ok, state} <- do_create_user({flashes, assigns}, token),
         {:ok, state} <- do_delete(state),
         {:ok, state} <- do_status_change(state, :closed) do
      state
    else
      {:error, state} -> state
    end
  end

  @impl true
  def handle_post(%{"action" => "edit"}, flashes, assigns, _token) do
    {%{flashes | mode: :edit}, assigns}
  end

  @impl true
  def handle_post(%{"action" => "post"}, flashes, assigns, token) do
    with {:ok, state} <- do_create_user({flashes, assigns}, token),
         {:ok, state} <- do_save(state),
         {:ok, state} <- do_post(state),
         {:ok, state} <- do_status_change(state, :closed) do
      state
    else
      {:error, state} -> state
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

  defp do_status_change({flashes, %TheaterState{} = assigns}, status) do
    {:ok, {flashes, %{assigns | status: status}}}
  end

  defp do_create_user({%SeatState{user: nil} = flashes, assigns}, token) do
    user = Accounts.create_user!()
    Accounts.update(token, user: user)
    {:ok, {%{flashes | user: user}, assigns}}
  end

  defp do_create_user(state, _token), do: {:ok, state}

  defp do_post({%SeatState{} = flashes, %TheaterState{} = assigns}) do
    assigns.message
    |> Messages.post_message(flashes.user)
    |> handle_message_error(flashes, assigns)
  end

  defp do_save({%SeatState{} = flashes, %TheaterState{message: %Message{id: nil}} = assigns}) do
    assigns.message
    |> Messages.create_draft(flashes.user)
    |> handle_message_error(flashes, assigns)
  end

  defp do_save({flashes, assigns}), do: {:ok, {flashes, assigns}}

  defp do_save(
         {%SeatState{} = flashes, %TheaterState{message: %Message{id: nil}} = assigns},
         subject,
         body
       ) do
    %{assigns.message | subject: subject, body: body}
    |> Messages.create_draft(flashes.user)
    |> handle_message_error(flashes, assigns)
  end

  defp do_save(
         {%SeatState{} = flashes, %TheaterState{} = assigns},
         subject,
         body
       ) do
    assigns.message
    |> Messages.update_draft(%{subject: subject, body: body}, flashes.user)
    |> handle_message_error(flashes, assigns)
  end

  defp do_delete({%SeatState{} = flashes, %TheaterState{} = assigns}) do
    assigns.message
    |> Messages.delete_draft(flashes.user)
    |> handle_message_error(flashes, assigns)
  end

  defp handle_message_error({:ok, message}, flashes, assigns) do
    {:ok, {flashes, %{assigns | message: message}}}
  end

  defp handle_message_error({:error, :forbidden}, flashes, assigns) do
    {:error, {%{flashes | flash_error: dgettext("error", "Not authorized")}, assigns}}
  end

  defp handle_message_error({:error, reason}, flashes, assigns) do
    {:error, {%{flashes | flash_error: inspect(reason)}, assigns}}
  end

  @impl true
  def render(%{
        user: user,
        target_user: target,
        message: message,
        status: status,
        flash_info: info,
        flash_error: error,
        mode: mode,
        html: html
      }) do
    %{
      "_title" => title(mode),
      "_head" => head_meta(status, user),
      Ids.flash_info_div() => App.flash(:info, info),
      Ids.flash_error_div() => App.flash(:error, error),
      Ids.inner_content() => page_content(mode, message, user, target, html)
    }
  end

  defp head_meta(:open, _user), do: Theater.status_meta(:open)

  defp head_meta(status, user) do
    [
      Theater.status_meta(status),
      Theater.redirect_meta(homepage(user))
    ]
  end

  defp homepage(nil), do: ~p"/landing"
  defp homepage(%User{id: 1}), do: ~p"/bridge"
  defp homepage(%User{id: user_id}), do: ~p"/conversation/#{user_id}"

  defp title(:preview), do: gettext("Previewing")
  defp title(:edit), do: gettext("Editing")

  defp page_content(:edit, message, user, target, _html) do
    Compose.edit_page(message, user, target)
  end

  defp page_content(:preview, message, user, target, html) do
    Compose.preview_page(message, user, target, html)
  end
end
