defmodule Mjw.Defaults do
  @moduledoc false

  def web_domain() do
    case Application.fetch_env(:mjw, :default_web_domain) do
      {:ok, v} -> v
      _ -> "localhost"
    end
  end

  def session_ttl() do
    case Application.fetch_env(:mjw, :session_ttl) do
      {:ok, v} -> v
      # 90 days
      _ -> 90 * 24 * 3600
    end
  end

  def remember_key_length() do
    case Application.fetch_env(:mjw, :remember_key_length) do
      {:ok, v} -> v
      _ -> 6
    end
  end
end
