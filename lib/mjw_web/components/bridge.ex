defmodule MjwWeb.Components.Bridge do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomContainer, Html}
  alias Mjw.Accounts.User

  def bridge_page(list) do
    CustomContainer.shadow(
      Ids.conversation_list(),
      [~p"/css/preflight.css", ~p"/css/bridge.css"],
      conversation_list(list),
      class: "content-text"
    )
  end

  defp conversation_list(list) do
    {:table,
     [
       {:thead,
        {:tr,
         [
           {:th, gettext("from")},
           {:th, gettext("last received")},
           {:th, gettext("unread")},
           {:th, gettext("total")}
         ]}},
       {:tbody,
        Enum.map(list, fn %{
                            user: %User{name: name},
                            last_received: date,
                            unread_count: unread,
                            total_count: total
                          } ->
          {:tr,
           [
             {:td, Html.escape(name)},
             {:td, {:"local-date", date_string(date)}},
             {:td, to_string(unread)},
             {:td, to_string(total)}
           ]}
        end)}
     ], class: "conversation-list"}
  end

  defp date_string(date) do
    date
    |> DateTime.from_naive!("Etc/UTC")
    |> DateTime.to_iso8601()
  end
end
