defmodule MjwWeb.Components.Landing do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Cinemux.{CustomAction, CustomContainer}

  def landing_page() do
    {:div,
     CustomContainer.shadow(
       Ids.landing_container(),
       [~p"/css/common.css", ~p"/css/landing.css"],
       {:div, landing_container(), class: "landing-container"},
       class: ["pane", "pane1of1"]
     ), class: "viewport"}
  end

  def landing_container() do
    [
      {:section, landing_hero(), class: "landing-section landing-hero"},
      {:section, what_is_dmail(), class: "landing-section"},
      {:section, what_it_cannot_do(), class: "landing-section"},
      {:section, call_to_action(), class: "landing-section"}
    ]
  end

  defp landing_hero() do
    [
      {:h1, gettext("Mails Just Work")},
      {:h3,
       [
         {:span, gettext("This is an ")},
         {:a, "DMail", href: "https://blog.roastidio.us/posts/form_entered_direct_mail/"},
         {:span, gettext("instance")}
       ]},
      {:h4, gettext("Friendly to human and hostile to robots")},
      {:h4,
       [
         gettext("This instance is owned by: "),
         {:a, gettext("Derek"), href: "https://blog.3qin.us/"}
       ]}
    ]
  end

  defp what_is_dmail() do
    [
      {:h3, gettext("Have an one-on-one coversation with me")},
      {:ul,
       [
         {:li, gettext("Write your message here in the browser.")},
         {:li, gettext("Read my replies here too.")},
         {:li, gettext("There is no intermediatry and onlookers.")},
         {:li, gettext("I own this domain name, this instance, and all the data.")},
         {:li, gettext("If you host your own instance, others can write to you too.")}
       ]}
    ]
  end

  defp what_it_cannot_do() do
    [
      {:h3, gettext("Things that are purposely left out:")},
      {:ul,
       [
         {:li, gettext("Sending attachments. Send links instead.")},
         {:li, gettext("Writing to multiple recipients. Write to them seperately.")},
         {:li, gettext("Composing arbitrary HTML message. A subset of Markdown only.")},
         {:li, gettext("Automatic messages handling. Don't be a robot!")}
       ]}
    ]
  end

  defp call_to_action() do
    [
      {:h1, gettext("Fed up with EMail? try DMail!")},
      {:h4,
       [
         {:button,
          [
            gettext("Write"),
            CustomAction.stash("action", "write"),
            CustomAction.post()
          ], class: "button"},
         gettext(" to me here!")
       ]},
      {:h4,
       [
         {:a, gettext("Get"), href: "https://github.com/derek-zhou/mjw"},
         gettext(" MJW, the implementation by me!")
       ]},
      {:h4, gettext("Write your own DMail implementation!")}
    ]
  end
end
