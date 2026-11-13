defmodule MjwWeb.CommonLayout do
  @moduledoc """
  I am the callback module for the common lahyout for most of pages
  """

  use MjwWeb, :scene

  alias Multiplex.Html

  @impl true
  def render(_), do: {:html, [head: html_head(), body: []], lang: "en"}

  defp html_head() do
    [
      {:meta, nil, charset: "utf-8"},
      {:meta, nil, name: "viewport", content: "width=device-width, initial-scale=1.0"},
      {:link, nil,
       rel: "icon", type: "image/png", href: ~p"/images/mjw_logo.png", sizes: "64x64"},
      {:title, "Welcome to Mjw!"},
      Html.styles([~p"/css/common.css", ~p"/css/app.css"]),
      {:script, [], type: "module", src: ~p"/js/multiplex.js"}
    ]
  end
end
