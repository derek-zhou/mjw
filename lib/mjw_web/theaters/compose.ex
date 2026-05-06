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
  alias MjwWeb.Ids
  alias MjwWeb.Compose.{TheaterState, SeatState}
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
  def init(message), do: {:ok, %TheaterState{message: message}}

  @impl true
  def init_flashes(
        %TheaterState{message: message},
        _params,
        session,
        0
      ) do
    # only allow one seat, first come first serve
    {:ok,
     %SeatState{user: session[:user]}
     |> pick_init_mode(message.external_id)
     |> add_html(message)}
  end

  @impl true
  def init_flashes(_theater, _params, _session, _seats), do: {:error, :unauthorized}

  defp add_html(%SeatState{} = state, %Message{body: body}) do
    case Messages.preview_body(body) do
      {:ok, html} -> %{state | html: html}
      _ -> %{state | flash_error: dgettext("error", "Illegal Markdown syntax")}
    end
  end

  defp pick_init_mode(state, nil), do: state
  defp pick_init_mode(%SeatState{} = state, _), do: %{state | mode: :preview}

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
        assigns,
        token
      ) do
    with {:ok, state} <- do_create_user({flashes, assigns}, token),
         {:ok, state} <- do_save(state, subject, body),
         {:ok, state} <- do_mode_change(state, :preview) do
      state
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
  def handle_post(
        %{
          "action" => "post",
          "subject" => subject,
          "body" => body
        },
        flashes,
        assigns,
        token
      ) do
    with {:ok, state} <- do_create_user({flashes, assigns}, token),
         {:ok, state} <- do_save(state, subject, body),
         {:ok, state} <- do_post(state),
         {:ok, state} <- do_status_change(state, :closed) do
      state
    else
      {:error, state} -> state
    end
  end

  defp do_mode_change({%SeatState{} = flashes, assigns}, mode) do
    {:ok, {%{flashes | mode: mode}, assigns}}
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
  def render(%{user: user, status: status}) do
    %{
      "_title" => gettext("Composing a letter"),
      "_head" => head_meta(status, user),
      Ids.inner_content() => []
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
end
