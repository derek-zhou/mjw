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

  require Logger
  @running_timeout 600_000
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
  def timeout(%TheaterState{status: :open}), do: @running_timeout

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
        assigns
      ) do
    with {:ok, state} <- do_create_user({flashes, assigns, []}),
         {:ok, state} <- do_save(state, subject, body),
         {:ok, state} <- do_mode_change(state, :preview) do
      state
    else
      {:error, state} -> state
    end
  end

  @impl true
  def handle_post(%{"action" => "delete"}, flashes, assigns) do
    with {:ok, state} <- do_create_user({flashes, assigns, []}),
         {:ok, state} <- do_delete(state) do
      state
    else
      {:error, state} -> state
    end
  end

  @impl true
  def handle_post(%{"action" => "edit"}, flashes, assigns) do
    with {:ok, state} <- do_mode_change({flashes, assigns, []}, :edit) do
      state
    else
      {:error, state} -> state
    end
  end

  @impl true
  def handle_post(
        %{
          "action" => "post",
          "subject" => subject,
          "body" => body
        },
        flashes,
        assigns
      ) do
    with {:ok, state} <- do_create_user({flashes, assigns, []}),
         {:ok, state} <- do_save(state, subject, body),
         {:ok, state} <- do_post(state),
         {:ok, state} <- do_status_change(state, :closed) do
      state
    else
      {:error, state} -> state
    end
  end

  defp do_mode_change({%SeatState{} = flashes, assigns, session_diff}, mode) do
    {:ok, {%{flashes | mode: mode}, assigns, session_diff}}
  end

  defp do_status_change({flashes, %TheaterState{} = assigns, session_diff}, status) do
    {:ok, {flashes, %{assigns | status: status}, session_diff}}
  end

  defp do_create_user({%SeatState{user: nil} = flashes, assigns, session_diff}) do
    user = Accounts.create_user!()
    {:ok, {%{flashes | user: user}, assigns, [{:user, user} | session_diff]}}
  end

  defp do_create_user(state), do: {:ok, state}

  defp do_post({
         %SeatState{user: user} = flashes,
         %TheaterState{message: message} = assigns,
         session_diff
       }) do
    case Messages.post_message(message, user) do
      {:ok, message} ->
        {:ok, {flashes, %{assigns | message: message}, session_diff}}

      {:error, :forbidden} ->
        {:error,
         {%{flashes | flash_error: dgettext("error", "Not authorized")}, assigns, session_diff}}

      {:error, reason} ->
        {:error, {%{flashes | flash_error: inspect(reason)}, assigns, session_diff}}
    end
  end

  defp do_save(
         {
           %SeatState{user: user} = flashes,
           %TheaterState{message: message} = assigns,
           session_diff
         },
         subject,
         body
       ) do
    if message.id do
      case Messages.update_draft(message, %{subject: subject, body: body}, user) do
        {:ok, message} ->
          {:ok, {flashes, %{assigns | message: message}, session_diff}}

        {:error, reason} ->
          {:error, {%{flashes | flash_error: inspect(reason)}, assigns, session_diff}}
      end
    else
      case Messages.create_draft(%{message | subject: subject, body: body}, user) do
        {:ok, message} ->
          {:ok, {flashes, %{assigns | message: message}, session_diff}}

        {:error, reason} ->
          {:error, {%{flashes | flash_error: inspect(reason)}, assigns, session_diff}}
      end
    end
  end

  defp do_delete({
         %SeatState{user: user} = flashes,
         %TheaterState{message: message} = assigns,
         session_diff
       }) do
    if message.id do
      case Messages.delete_draft(message, user) do
        {:ok, message} ->
          {:ok, {flashes, %{assigns | status: :closed, message: message}, session_diff}}

        {:error, :forbidden} ->
          {:error,
           {%{flashes | flash_error: dgettext("error", "Not authorized")}, assigns, session_diff}}

        {:error, reason} ->
          {:error, {%{flashes | flash_error: inspect(reason)}, assigns, session_diff}}
      end
    else
      # not in the db, so just close
      {:ok, {flashes, %{assigns | status: :closed}, session_diff}}
    end
  end

  @impl true
  def render(_) do
    %{
      "_title" => gettext("Welcome, Stranger"),
      Ids.inner_content() => []
    }
  end
end
