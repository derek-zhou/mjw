defmodule MjwWeb.Components.Misc do
  @moduledoc """
  misc. components that are shared
  """
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomContainer, CustomAction}

  def flash_info(inner) do
    div = {:div, [inner, CustomAction.clear(Ids.flash_info_div())], class: "alert alert-info"}

    CustomContainer.shadow(
      Ids.flash_info_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      if(inner, do: div)
    )
  end

  def flash_error(inner) do
    div = {:div, [inner, CustomAction.clear(Ids.flash_error_div())], class: "alert alert-error"}

    CustomContainer.shadow(
      Ids.flash_error_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      if(inner, do: div)
    )
  end

  def local_date(date) do
    {:"local-date",
     date
     |> DateTime.from_naive!("Etc/UTC")
     |> DateTime.to_iso8601()}
  end

  def html_message(html, id, show? \\ true, actions \\ []) do
    CustomContainer.shadow(
      id,
      [~p"/css/common.css", ~p"/css/article.css"],
      if(show?, do: {:div, [html | actions], class: "html-container"})
    )
  end

  def action_button(text, action), do: button(text, action)

  def danger_button(text, action), do: button(text, action, "danger")

  def navi_button(text, target, classes \\ []) do
    href = target != nil && target
    {:a, text, href: href, disabled: target == nil, class: ["button" | List.wrap(classes)]}
  end

  defp button(text, action, classes \\ []) do
    {:button,
     [
       text,
       if(action, do: CustomAction.stash("action", action)),
       if(action, do: CustomAction.post())
     ], disabled: !action, class: ["button" | List.wrap(classes)]}
  end
end
