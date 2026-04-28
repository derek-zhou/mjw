defmodule MjwWeb.Components.Config do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomAction, CustomContainer}
  alias Mjw.Accounts.User

  def config_page(user) do
    {:div,
     CustomContainer.shadow(
       Ids.dialog_container(),
       [~p"/css/preflight.css", ~p"/css/dialog.css"],
       config_dialog(user)
     ), class: "content-text"}
  end

  defp config_dialog(user) do
    [
      {:section, user_config_box(user)},
      {:p, gettext("There is no need to register, everyone is invited!"), class: "footnote"}
    ]
  end

  defp user_config_box(%User{name: name, fed_mail: fed_mail}) do
    [
      {:h1, [gettext("Please tell me your name and FEDMail address: ")]},
      {:form,
       [
         {:input, name, type: "text", placeholder: gettext("Your name here"), name: "name"},
         {:input, fed_mail,
          type: "text", placeholder: gettext("Your FEDMail address here"), name: "fed_mail"},
         CustomAction.stash("action", "save"),
         CustomAction.post()
       ], action: ~p"/config", method: "post"}
    ]
  end
end
