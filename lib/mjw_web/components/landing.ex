defmodule MjwWeb.Components.Landing do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomAction, CustomContainer}

  def landing_page() do
    CustomContainer.shadow(
      Ids.landing_container(),
      [~p"/css/preflight.css", ~p"/css/landing.css"],
      {:div, landing_container(), class: "landing-container"}
    )
  end

  def landing_container() do
    [
      {:section, landing_hero(), class: "landing-section landing-hero"},
      {:section, what_is_fedmail(), class: "landing-section"},
      {:section, what_it_cannot_do(), class: "landing-section"},
      {:section, call_to_action(), class: "landing-section"}
    ]
  end

  defp landing_hero() do
    [
      {:h1, gettext("Mails Just Work")},
      {:h3,
       [
         {:span, gettext("This is ")},
         {:a, gettext("FedMail"),
          href: "https://blog.roastidio.us/posts/form_entered_direct_mail/"},
         {:span, gettext(", an EMail replacement")}
       ]},
      {:h4, gettext("Friendly to human and hostile to robots")},
      {:h4, [gettext("This instance is owned by: "), "Derek"]}
    ]
  end

  defp what_is_fedmail() do
    [
      {:h3, gettext("Have a one-on-one coversation")},
      {:ul,
       [
         {:li, gettext("You don't need anything else to have a conversation with me.")},
         {:li, gettext("You need to host your own FedMail instance so others can write to you.")},
         {:li, gettext("If you have your own FedMail instance, you will own all your data.")}
       ]}
    ]
  end

  defp what_it_cannot_do() do
    [
      {:h3, gettext("Things that are purposedly left out:")},
      {:ul,
       [
         {:li, gettext("Sending attachments. Send links instead.")},
         {:li, gettext("Writing to multiple recipients. Write to them seperately.")},
         {:li, gettext("Composing arbitrary HTML mail. Limited Markdown formating only.")},
         {:li, gettext("Automatic mail handling. Don't be or hire a robot!")}
       ]}
    ]
  end

  defp call_to_action() do
    [
      {:h1, gettext("Fed up with EMail? try FedMail!")},
      {:h4,
       [
         {:a,
          [
            gettext("Write"),
            CustomAction.stash("action", "compose"),
            CustomAction.post(~p"/common")
          ]},
         gettext(" to me here!")
       ]},
      {:h4,
       [
         {:a,
          [
            gettext("Host and tell me"),
            CustomAction.stash("action", "config"),
            CustomAction.post(~p"/common")
          ]},
         gettext(" your own FedMail instance!")
       ]},
      {:h4,
       [
         {:a, gettext("Contribute"), href: ""},
         gettext(" to MJW, the implementation by me!")
       ]},
      {:h4, gettext("Write your own FedMail implementation!")}
    ]
  end
end
