defmodule MjwWeb.WaitingRoom.TheaterState do
  defstruct [
    # the host user this waiting room is about 
    :host,
    # the guest user visiting
    :guest,
    # the status of this room, one of :init, :attested, :accepted or :rejected
    status: :init,
    # the chat history
    remarks: [],
    # the sequence number that increment per remark
    sequence: 0
  ]
end

defmodule MjwWeb.WaitingRoom.SeatState do
  defstruct [
    # the connected user, could be peer or the superuser
    :user,
    :flash_info,
    :flash_error
  ]
end

defmodule MjwWeb.WaitingRoom do
  @moduledoc """
  I am the callback module for the waiting room theater.
  In the waiting room, the host and one guest can have a chat, share files and pictures.
  The host can also close the room at any time, with or without attesting the guest to
  be the same identity as the host. It can be useful to admit the second device of the user
  """

  use MjwWeb, :theater
  alias MjwWeb.WaitingRoom.{TheaterState, SeatState}
  alias MjwWeb.Components.WaitingRoom
  alias Mjw.{Accounts, Remark}
  alias Mjw.Accounts.User

  require Logger

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def pre_flight(path_info, %{user: %User{id: user_id}}, _token) do
    case Integer.parse(List.last(path_info)) do
      {^user_id, ""} -> :ok
      _ -> {:error, :forbidden}
    end
  end

  @impl true
  def pre_flight(_path_info, _session, _token), do: {:error, :forbidden}

  @impl true
  def init_assigns(host) do
    Remark.init()
    {:ok, %TheaterState{host: host}}
  end

  @impl true
  def start(path_info) do
    with {c_id, ""} <- Integer.parse(List.last(path_info)),
         user when user != nil <- Accounts.get_user(c_id) do
      start_me(~p"/waiting_room/#{c_id}", user)
    else
      _ ->
        {:error, :not_found}
    end
  end

  @impl true
  def cleanup(_assigns) do
    Remark.cleanup()
    :terminate
  end

  @impl true
  def init_flashes(
        flashes,
        %TheaterState{host: %User{id: host_id}, status: :init},
        _params,
        %{user: %User{id: host_id} = user},
        _token
      ) do
    flashes = if flashes, do: flashes, else: %SeatState{}
    {:ok, %{flashes | user: user, flash_info: nil, flash_error: nil}}
  end

  @impl true
  def init_flashes(
        flashes,
        %TheaterState{guest: %User{id: guest_id}, status: :init},
        _params,
        %{user: %User{id: guest_id} = user},
        _token
      ) do
    # same guest is allowed
    flashes = if flashes, do: flashes, else: %SeatState{}
    {:ok, %{flashes | user: user, flash_info: nil, flash_error: nil}}
  end

  @impl true
  def init_flashes(
        flashes,
        %TheaterState{guest: %User{id: guest_id}, status: :attested},
        _params,
        %{user: %User{id: guest_id} = user},
        _token
      ) do
    # same guest is allowed
    flashes = if flashes, do: flashes, else: %SeatState{}
    {:ok, %{flashes | user: user, flash_info: nil, flash_error: nil}}
  end

  @impl true
  def init_flashes(
        flashes,
        %TheaterState{guest: nil, status: :init} = assigns,
        _params,
        %{user: user},
        _token
      ) do
    # first guest is allowed
    flashes = if flashes, do: flashes, else: %SeatState{}
    {:ok, %{flashes | user: user, flash_info: nil, flash_error: nil}, %{assigns | guest: user}}
  end

  @impl true
  def init_flashes(
        nil,
        %TheaterState{guest: nil, status: :init} = assigns,
        _params,
        _session,
        token
      ) do
    # create the user on demand
    user = Accounts.create_user!()
    Accounts.update(token, user: user)
    {:ok, %SeatState{user: user}, %{assigns | guest: user}}
  end

  @impl true
  def init_flashes(_flashes, _assigns, _params, _session, _token) do
    # nobody else is allowed
    {:error, :forbidden}
  end

  @impl true
  def handle_info({:update, mid, msg}, %TheaterState{remarks: remarks} = assigns) do
    %{assigns | remarks: Remark.update(remarks, mid, msg)}
  end

  @impl true
  def handle_post(
        %{"action" => "attest"},
        %SeatState{user: %User{id: host_id}} = flashes,
        %TheaterState{host: %User{id: host_id}, status: :init} = assigns,
        _token
      ) do
    {flashes, %{assigns | status: :attested}}
  end

  @impl true
  def handle_post(
        %{"action" => "reject"},
        %SeatState{user: %User{id: host_id}} = flashes,
        %TheaterState{host: %User{id: host_id}, status: :init} = assigns,
        _token
      ) do
    {flashes, %{assigns | status: :rejected}}
  end

  @impl true
  def handle_post(
        %{"action" => "reject"},
        %SeatState{user: %User{id: guest_id}} = flashes,
        %TheaterState{guest: %User{id: guest_id}, status: :attested} = assigns,
        _token
      ) do
    {flashes, %{assigns | status: :rejected}}
  end

  @impl true
  def handle_post(
        %{"action" => "accept"},
        %SeatState{user: %User{id: guest_id}} = flashes,
        %TheaterState{
          guest: %User{id: guest_id},
          host: host,
          status: :attested
        } = assigns,
        token
      ) do
    Accounts.update(token, user: host)
    {flashes, %{assigns | status: :accepted}}
  end

  @impl true
  def handle_post(
        %{"action" => "remark", "content" => text},
        %SeatState{user: %User{id: user_id}} = flashes,
        %TheaterState{remarks: remarks, sequence: sequence, status: :init} = assigns,
        _token
      ) do
    now = NaiveDateTime.utc_now()
    trimmed = String.trim(text)

    remark =
      case URI.parse(trimmed) do
        %URI{scheme: "https"} -> Remark.link(trimmed, sequence, now, user_id)
        %URI{scheme: "http"} -> Remark.link(trimmed, sequence, now, user_id)
        _ -> Remark.text(trimmed, sequence, now, user_id)
      end

    {flashes, %{assigns | remarks: [remark | remarks], sequence: sequence + 1}}
  end

  @impl true
  def handle_post(_params, %SeatState{} = flashes, assigns, _token) do
    {%{flashes | flash_error: dgettext("errors", "action not permitted")}, assigns}
  end

  @impl true
  def handle_upload(
        data,
        %{type: type, subtype: subtype, filename: filename},
        %SeatState{user: %User{id: user_id}} = flashes,
        %TheaterState{sequence: sequence, remarks: remarks, status: :init} = assigns,
        _token
      ) do
    with :ok <- Remark.save(data, sequence, type, subtype) do
      now = NaiveDateTime.utc_now()

      remark =
        case {type, subtype} do
          {"image", "jpeg"} -> Remark.jpeg(sequence, now, user_id)
          _ -> Remark.file(filename, sequence, now, user_id)
        end

      {flashes, %{assigns | remarks: [remark | remarks], sequence: sequence + 1}}
    else
      _error ->
        {%{flashes | flash_error: dgettext("errors", "saving upload failed")}, assigns}
    end
  end

  @impl true
  def handle_upload(_data, _params, %SeatState{} = flashes, assigns, _token) do
    {%{flashes | flash_error: dgettext("errors", "action not permitted")}, assigns}
  end

  @impl true
  def pre_render(%SeatState{user: %User{id: user_id}}, %TheaterState{status: :rejected}) do
    # once rejected, everyone back to their own conversation
    {:redirect, ~p"/conversation/#{user_id}"}
  end

  @impl true
  def pre_render(
        %SeatState{user: %User{id: host_id}},
        %TheaterState{host: %User{id: host_id}, status: :attested}
      ) do
    # once attested, host go back to their coonversation
    {:redirect, ~p"/conversation/#{host_id}"}
  end

  @impl true
  def pre_render(_flashes, %TheaterState{host: %User{id: host_id}, status: :accepted}) do
    # once accepted, everyone move to the host conversation
    {:redirect, ~p"/conversation/#{host_id}"}
  end

  @impl true
  def pre_render(_flashes, _assigns), do: :ok

  @impl true
  def render(%{host: %User{id: host_id}} = assigns) do
    %{
      "_title" => [gettext("User "), "#{host_id}", gettext("'s waiting room")],
      "_" => WaitingRoom.waiting_room_page(assigns)
    }
  end
end
