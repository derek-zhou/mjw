defmodule MjwWeb.Components.Conversation do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomContainer, CustomAction}

  defp flash_info(nil) do
    CustomContainer.shadow(
      Ids.flash_info_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      []
    )
  end

  defp flash_info(inner) do
    CustomContainer.shadow(
      Ids.flash_info_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      {:div, [inner, CustomAction.clear(Ids.flash_info_div())], class: "alert alert-info"}
    )
  end

  defp flash_error(nil) do
    CustomContainer.shadow(
      Ids.flash_error_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      []
    )
  end

  defp flash_error(inner) do
    CustomContainer.shadow(
      Ids.flash_error_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      {:div, [inner, CustomAction.clear(Ids.flash_error_div())], class: "alert alert-error"}
    )
  end

  def conversation_page(%{editor: nil, flash_info: info, flash_error: error} = assigns) do
    # 1 pane, just message lists
    {:div,
     {:div,
      [
        flash_info(info),
        flash_error(error),
        message_list(assigns)
      ], class: ["pane", "pane1of1"]}, class: "viewport"}
  end

  def conversation_page(%{flash_info: info, flash_error: error} = assigns) do
    # 2 panes, editor and message list
    {:div,
     [
       {:div,
        [
          flash_info(info),
          flash_error(error),
          message_editor(assigns)
        ], class: ["pane", "pane1of2"]},
       {:div, message_list(assigns), class: ["pane", "pane2of2"]}
     ], class: "viewport"}
  end

  defp message_editor(_assigns) do
    []
  end

  defp message_list(_assigns) do
    []
  end
end
