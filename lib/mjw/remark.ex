defmodule Mjw.Remark do
  @moduledoc """
  I model chat messages in a chat application
  """

  defstruct [
    :timestamp,
    :from,
    # must be legal HTML AST or a string
    :message,
    # sequence id
    id: 0
  ]

  alias Mjw.Parser
  alias Multiplex.Html

  require Logger

  @doc """
  save upload as a file
  """
  def save(data, version, type, subtype) do
    path =
      Path.join([
        upload_dir(),
        to_string(:erlang.pid_to_list(self())),
        local_name(version, type, subtype)
      ])

    File.write(path, data)
  end

  @doc """
  initialize the upload dir
  """
  def init() do
    upload_dir = Path.join(upload_dir(), to_string(:erlang.pid_to_list(self())))
    File.rm_rf(upload_dir)
    File.mkdir_p(upload_dir)
  end

  @doc """
  cleanup the upload dir
  """
  def cleanup() do
    upload_dir = Path.join(upload_dir(), to_string(:erlang.pid_to_list(self())))
    File.rm_rf(upload_dir)
  end

  @doc """
  update the message in a list of remarks
  """
  def update([], _mid, _msg), do: []

  def update([%__MODULE__{id: mid} = head | tail], mid, msg) do
    [%{head | message: msg} | tail]
  end

  def update([head | tail], mid, msg) do
    [head | update(tail, mid, msg)]
  end

  @doc """
  a remark consists of a link
  """
  def link(url, version, now, user_id) do
    fetch_preview(url, version)
    escaped = Html.escape(url)
    node = {:a, escaped, href: escaped}
    %__MODULE__{id: version, timestamp: now, from: user_id, message: Html.export(node)}
  end

  @doc """
  a remark consists of a text
  """
  def text(text, version, now, user_id) do
    html =
      try do
        {_, res} = Parser.parse(text)
        XmlBuilder.generate(res.ast, format: :none, empty: :squeezed)
      rescue
        _ ->
          Logger.error("#{text} fail to parse as markdown")
          text
      end

    %__MODULE__{id: version, timestamp: now, from: user_id, message: html}
  end

  @doc """
  a remark consists of a file upload
  """
  def file(filename, version, now, user_id) do
    escaped = Html.escape(filename)
    path = "/uploads/#{:erlang.pid_to_list(self())}/#{version}.bin"
    node = {:a, escaped, class: "attachment", target: "_blank", download: escaped, href: path}
    %__MODULE__{id: version, timestamp: now, from: user_id, message: Html.export(node)}
  end

  @doc """
  a remark consists of a jpeg upload
  """
  def jpeg(version, now, user_id) do
    path = "/uploads/#{:erlang.pid_to_list(self())}/#{version}.jpg"
    node = {:img, nil, src: path}
    %__MODULE__{id: version, timestamp: now, from: user_id, message: Html.export(node)}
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

  defp upload_dir(), do: Path.join([:code.priv_dir(:mjw), "static", "uploads"])
end
