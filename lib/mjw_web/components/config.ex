defmodule MjwWeb.Components.Config do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomAction, CustomContainer}
  alias Mjw.Accounts.User

  def config_page(user) do
    CustomContainer.shadow(
      Ids.dialog_container(),
      [~p"/css/common.css", ~p"/css/dialog.css"],
      config_dialog(user),
      class: "content-text"
    )
  end

  defp config_dialog(user) do
    [
      {:section, user_config_box(user)},
      {:p, gettext("There is no need to register, everyone is invited!"), class: "footnote"}
    ]
  end

  defp user_config_box(user) do
    {name, fed_mail} =
      case user do
        %User{name: name, fed_mail: fed_mail} -> {name, fed_mail}
        _ -> {"Guest", ""}
      end

    {:form,
     [
       {:div,
        [
          {:h2, [gettext("User Information: ")]},
          {:section,
           [
             {:div,
              [
                {:label, gettext("The name you would like to be called: ")},
                {:input, nil, value: name, type: "text", name: "name"}
              ], class: "line"},
             {:div,
              [
                {:label,
                 gettext("The FEDMail address you would like the replies to be sent to: ")},
                {:input, nil,
                 value: fed_mail,
                 placeholder: "https://example.com/",
                 type: "text",
                 name: "fed_mail"}
              ], class: "line"}
           ]}
        ], class: "form-body"},
       {:div,
        [
          {:input, nil, type: "submit", value: gettext("save"), class: "button"},
          {:button,
           [
             gettext("cancel"),
             CustomAction.stash("action", "cancel"),
             CustomAction.post()
           ], type: "reset", class: "button"}
        ], class: "toolbar"},
       CustomAction.stash("action", "save"),
       CustomAction.post()
     ], action: ~p"/config", method: "post"}
  end
end
