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
end
