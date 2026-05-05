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
      {:h1, [gettext("User Information: ")]},
      {:form,
       [
         {:div,
          {:label,
           [
             gettext("The name you would like to ba called: "),
             {:input, nil, value: name, type: "text", name: "name"}
           ]}, class: "field"},
         {:div,
          {:label,
           [
             gettext("The FEDMail address you would like the replies to be sent to: "),
             {:input, nil,
              value: fed_mail, placeholder: "https://example.com/", type: "text", name: "fed_mail"}
           ]}, class: "field"},
         CustomAction.stash("action", "save"),
         CustomAction.post()
       ], action: ~p"/config", method: "post"}
    ]
  end
end
