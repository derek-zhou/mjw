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
  alias Mjw.{Parser, Accounts}
  alias Mjw.Accounts.User
  alias Multiplex.Html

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
  def init_assigns(host), do: {:ok, %TheaterState{host: host}}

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
  def init_flashes(
        flashes,
        %TheaterState{host: %User{id: user_id}, status: :ini},
        _params,
        %{user: %User{id: user_id} = user},
        _token
      ) do
    flashes = if flashes, do: flashes, else: %SeatState{}
    {:ok, %{flashes | user: user, flash_info: nil, flash_error: nil}}
  end

  @impl true
  def init_flashes(
        flashes,
        %TheaterState{guest: %User{id: user_id}, status: :init},
        _params,
        %{user: %User{id: user_id} = user},
        _token
      ) do
    # same guest is allowed
    flashes = if flashes, do: flashes, else: %SeatState{}
    {:ok, %{flashes | user: user, flash_info: nil, flash_error: nil}}
  end

  @impl true
  def init_flashes(
        flashes,
        %TheaterState{guest: %User{id: user_id}, status: :attested},
        _params,
        %{user: %User{id: user_id} = user},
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
  def init_flashes(_flashes, _assigns, _params, _session, _token) do
    # nobody else is allowed
    {:error, :forbidden}
  end

  @impl true
  def handle_info({:update, mid, msg}, %TheaterState{remarks: remarks} = assigns) do
    %{assigns | remarks: update_remarks(remarks, mid, msg)}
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
        %TheaterState{guest: %User{id: guest_id}, status: :attested} = assigns,
        _token
      ) do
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
        %URI{scheme: "https"} -> link_remark(trimmed, sequence, now, user_id)
        %URI{scheme: "http"} -> link_remark(trimmed, sequence, now, user_id)
        _ -> text_remark(trimmed, sequence, now, user_id)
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
    with :ok <- save_upload(data, sequence, type, subtype) do
      now = NaiveDateTime.utc_now()

      remark =
        case {type, subtype} do
          {"image", "jpeg"} -> jpeg_remark(sequence, now, user_id)
          _ -> file_remark(filename, sequence, now, user_id)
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
  def render(%{host: %User{id: host_id}}) do
    %{
      "_title" => [gettext("User "), "#{host_id}", gettext("'s waiting room")]
    }
  end

  defp update_remarks([], _mid, _msg), do: []

  defp update_remarks([{mid, ts, from, _old} | tail], mid, msg) do
    [{mid, ts, from, msg} | tail]
  end

  defp update_remarks([head | tail], mid, msg) do
    [head | update_remarks(tail, mid, msg)]
  end

  defp link_remark(url, version, now, user_id) do
    fetch_preview(url, version)
    escaped = Html.escape(url)
    node = {:a, escaped, href: escaped}
    {version, now, user_id, Html.export(node)}
  end

  defp text_remark(text, version, now, user_id) do
    html =
      try do
        {_, res} = Parser.parse(text)
        XmlBuilder.generate(res.ast, format: :none, empty: :squeezed)
      rescue
        _ ->
          Logger.error("#{text} fail to parse as markdown")
          text
      end

    {version, now, user_id, html}
  end

  defp file_remark(filename, version, now, user_id) do
    escaped = Html.escape(filename)
    path = "/uploads/#{:erlang.pid_to_list(self())}/#{version}.bin"
    node = {:a, escaped, class: "attachment", target: "_blank", download: escaped, href: path}
    {version, now, user_id, Html.export(node)}
  end

  defp jpeg_remark(version, now, user_id) do
    path = "/uploads/#{:erlang.pid_to_list(self())}/#{version}.jpg"
    node = {:img, nil, src: path}
    {version, now, user_id, Html.export(node)}
  end

  defp fetch_preview(url, mid) do
    from = self()

    spawn(fn ->
      case get_preview(url) do
        nil ->
          :ok

        {:error, reason} ->
          Logger.error(reason)

        {title, site, description, thumbnail} ->
          preview = preview_meta(url, title, site, description, thumbnail)
          send(from, {:update, mid, preview})
      end
    end)
  end

  defp get_preview(url) do
    case body_from_url(url, 2) do
      {:error, reason} -> {:error, reason}
      body -> parse_html(body)
    end
  end

  defp body_from_url(_url, -1) do
    {:error, "Too much redirect"}
  end

  defp body_from_url(url, redirect_count) do
    # I have to disable ssl verification. otherwise a lot will be rejected
    case HTTPoison.get(
           url,
           [
             {"Accept", "text/html, application/xhtml+xml"},
             {"Accept-Encoding", "gzip, compress"}
           ],
           follow_redirect: false,
           max_body_length: 1_000_000,
           timeout: 8000,
           recv_timeout: 5000
         ) do
      {:error, %HTTPoison.Error{reason: reason}} ->
        {:error, reason}

      {:ok, %HTTPoison.Response{status_code: 200, body: body, headers: headers}} ->
        case response_encoding(headers) do
          "gzip" -> body |> :zlib.gunzip()
          "compress" -> body |> :zlib.uncompress()
          _ -> body
        end

      {:ok, %HTTPoison.Response{status_code: code, headers: headers}}
      when code > 300 and code < 400 ->
        case location(headers) do
          nil ->
            {:error, "HTTP error code: " <> to_string(code)}

          new_url ->
            Logger.warning("#{url} redirect to #{new_url} at iteration #{redirect_count}")
            # make sure new url is not relative
            new_url = url |> URI.merge(new_url) |> to_string()
            body_from_url(new_url, redirect_count - 1)
        end

      {:ok, %HTTPoison.Response{status_code: code}} ->
        {:error, "HTTP error code: " <> to_string(code)}
    end
  end

  defp location(headers) do
    Enum.find_value(headers, fn {key, value} ->
      if String.downcase(key) == "location", do: value
    end)
  end

  defp response_encoding(headers) do
    Enum.find_value(headers, fn {key, value} ->
      if String.downcase(key) == "content-encoding", do: String.downcase(value)
    end)
  end

  defp parse_html(text) do
    case Floki.parse_document(text) do
      {:error, reason} ->
        {:error, reason}

      {:ok, tree} ->
        case parse_html_meta(tree) do
          {nil, nil, nil, _} ->
            nil

          {title, site, description, nil} ->
            {title, site, description, nil}

          {title, site, description, thumbnail} ->
            case URI.parse(thumbnail) do
              %URI{scheme: "https", port: 443, userinfo: nil} ->
                {title, site, description, thumbnail}

              _ ->
                {title, site, description, nil}
            end
        end
    end
  end

  defp parse_html_meta(tree) do
    {
      get_param(tree, "meta", "content", property: "og:title") ||
        get_text(tree, "title"),
      get_param(tree, "meta", "content", property: "og:site_name"),
      get_param(tree, "meta", "content", property: "og:description") ||
        get_param(tree, "meta", "content", name: "description"),
      get_param(tree, "meta", "content", property: "og:image")
    }
  end

  defp get_text(tree, tag) do
    case Floki.find(tree, tag) do
      [{^tag, _, children} | _] ->
        children |> Floki.text() |> String.trim()

      _ ->
        nil
    end
  end

  defp get_param(tree, tag, key, attrs) do
    query =
      Enum.reduce(attrs, tag, fn {attr, value}, selector ->
        selector <> "[#{attr}=\"#{value}\"]"
      end)

    node = Floki.find(tree, query)

    case Floki.attribute(node, key) do
      [head | _] ->
        case String.trim(head) do
          "" -> nil
          str -> str
        end

      _ ->
        nil
    end
  end

  defp preview_meta(url, title, site, description, thumbnail) do
    {:div,
     [
       {:div,
        [
          {:span, title, class: "title"},
          preview_site(site)
        ], class: "headline"},
       preview_thumbnail(url, thumbnail),
       preview_description(description),
       {:a, url, href: url, class: "url"}
     ], class: "card"}
  end

  defp preview_thumbnail(_url, nil), do: []

  defp preview_thumbnail(url, thumbnail) do
    {:div, {:a, {:img, nil, alt: "thumbnail", src: thumbnail}, href: url}, class: "thumbnail"}
  end

  defp preview_site(nil), do: []
  defp preview_site(site), do: {:span, [" | ", site], class: site}

  defp preview_description(nil), do: []
  defp preview_description(description), do: {:div, description, class: "description"}

  def local_name(version, "image", "jpeg"), do: "#{version}.jpg"
  def local_name(version, _, _), do: "#{version}.bin"

  defp save_upload(data, version, type, subtype) do
    path =
      Path.join([
        upload_dir(),
        to_string(:erlang.pid_to_list(self())),
        local_name(version, type, subtype)
      ])

    File.write(path, data)
  end

  defp upload_dir(), do: Path.join([:code.priv_dir(:roastidious), "static", "uploads"])
end
