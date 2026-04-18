defmodule MjwWeb.LocalePlug do
  @moduledoc """
  Fetch locale and set it for the Gettext backend.

  Detect locale in following order: params > session > accept-language header
  """

  @supported Gettext.known_locales(MjwWeb.Gettext)

  import Plug.Conn

  def init(options) do
    # initialize options
    options
  end

  def call(conn, _opts) do
    case conn.params["locale"] do
      locale when locale in @supported ->
        Gettext.put_locale(locale)

      _ ->
        case conn |> locales_from_accept_language() |> Enum.find_value(&validate_locale/1) do
          nil -> :ok
          locale -> Gettext.put_locale(locale)
        end
    end

    conn
  end

  # Accept-Language: en-US,en;q=0.9,zh-CN;q=0.8,zh;q=0.7
  defp locales_from_accept_language(conn) do
    case get_req_header(conn, "accept-language") do
      [value | _] ->
        values = String.split(value, ",")
        Enum.map(values, &resolve_locale_from_accept_language/1)

      _ ->
        []
    end
  end

  defp resolve_locale_from_accept_language(language) do
    language
    |> String.split(";")
    |> List.first()
    |> language_to_locale()
  end

  defp language_to_locale(language) do
    String.replace(language, "-", "_", global: false)
  end

  defp validate_locale(locale) when locale in @supported, do: locale

  defp validate_locale(locale) do
    case locale |> String.split("_") |> hd() do
      lang when lang in @supported -> lang
      _ -> nil
    end
  end
end
