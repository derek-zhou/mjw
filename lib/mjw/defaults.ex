defmodule Mjw.Defaults do
  @moduledoc false

  def session_ttl() do
    case Application.fetch_env(:mjw, :session_ttl) do
      {:ok, v} -> v
      # 30.5 days
      _ -> (30 * 24 + 12) * 3600
    end
  end
end
