defmodule MjwWeb.Components.App do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.CustomAction

  def flash(_type, nil), do: []

  def flash(:info, inner) do
    {:div, [inner, CustomAction.clear(Ids.flash_info_div())], class: "alert alert-info"}
  end

  def flash(:error, inner) do
    {:div, [inner, CustomAction.clear(Ids.flash_error_div())], class: "alert alert-error"}
  end

  def header_toolbar() do
    [
      {:a,
       [
         "\u{1F4DD}",
         CustomAction.stash("action", "compose"),
         CustomAction.post(~p"/common")
       ], class: "button"},
      {:a, "\u{1F527}", href: ~p"/config", class: "button"}
    ]
  end

  def header_toolbar(id) do
    [
      {:a,
       [
         "\u{1F4DD}",
         CustomAction.stash("action", "compose"),
         CustomAction.stash("conversation_id", to_string(id)),
         CustomAction.post(~p"/common")
       ], class: "button"},
      {:a, "\u{1F527}", href: ~p"/config", class: "button"}
    ]
  end

  def config_toolbar() do
    [
      {:a, "\u{1F527}", href: ~p"/config", class: "button"}
    ]
  end
end
