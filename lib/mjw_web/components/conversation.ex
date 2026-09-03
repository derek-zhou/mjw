defmodule MjwWeb.Components.Conversation do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomContainer, CustomAction, Html}
  alias Mjw.Messages
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User

  def conversation_page(peer, user, tree, messages, cursor, html) do
    is_me? = user.id == 1

    CustomContainer.shadow(
      Ids.mail_list(),
      [~p"/css/preflight.css", ~p"/css/conversation.css"],
      [
        mail_list_head(peer, user),
        mail_list(tree, messages, cursor, is_me?, html)
      ],
      class: "content-text"
    )
  end

  defp mail_list_head(%User{id: user_id, name: name}, %User{id: 1}) do
    {:div,
     [
       gettext("My conversation with "),
       Html.escape(name),
       gettext(", converstion id is: "),
       to_string(user_id)
     ], class: "message-list-head"}
  end

  defp mail_list_head(%User{id: user_id, name: name}, _user) do
    {:div,
     [
       gettext("Welcome, "),
       Html.escape(name),
       gettext("! Your assigned user id is: "),
       to_string(user_id),
       gettext(". "),
       {:a, gettext("Not what you expected?")}
     ], class: "message-list-head"}
  end

  defp mail_list(tree, messages, cursor, is_me?, html) do
    Enum.map(tree, fn {id, children} ->
      mail_list_node(id, children, messages, cursor, is_me?, html)
    end)
  end

  defp mail_list_node(id, children, messages, cursor, is_me?, html) do
    message = Map.get(messages, id)
    from_me? = Messages.from_me?(message)
    is_draft? = Messages.message_status(message) == :draft
    going_out? = (is_me? && from_me?) || (!is_me? && !from_me?)

    tag_icon =
      cond do
        is_draft? -> "📃"
        going_out? -> "📤"
        true -> "📥"
      end

    if is_draft? && !going_out? do
      []
    else
      [
        message_summary(message, id == cursor, tag_icon),
        message_detail(id, id == cursor, html),
        message_children(id, children, messages, cursor, is_me?, html)
      ]
    end
  end

  defp message_summary(%Message{} = message, selected?, tag_icon) do
    [
      subject_line(message, selected?),
      {:span, tag_icon, class: "message-tag"},
      {:span, date_string(message.updated_at), class: "message-date"},
      message_button(message)
    ]
  end

  defp subject_line(message, true) do
    {:span, Html.escape(message.subject), class: "message-subject"}
  end

  defp subject_line(message, false) do
    {:span,
     {:a,
      [
        Html.escape(message.subject),
        CustomAction.stash("action", "pick"),
        CustomAction.stash("message-id", to_string(message.id)),
        CustomAction.post()
      ]}, class: "message-subject"}
  end

  defp message_button(%Message{} = message) do
    if Messages.message_status(message) == :draft do
      {:a,
       [
         "\u{1F4DD}",
         CustomAction.stash("action", "edit"),
         CustomAction.stash("target", to_string(message.id)),
         CustomAction.post(~p"/common")
       ], class: "message-action button"}
    else
      {:a,
       [
         "\u{21A9}",
         CustomAction.stash("action", "reply"),
         CustomAction.stash("target", to_string(message.id)),
         CustomAction.post(~p"/common")
       ], class: "message-action button"}
    end
  end

  defp message_detail(id, true, html) do
    CustomContainer.shadow(
      Ids.message_text_div(id),
      [~p"/css/preflight.css", ~p"/css/article.css"],
      html,
      class: "user-content"
    )
  end

  defp message_detail(_id, false, _html), do: []

  defp message_children(_id, [], _message, _cursor, _is_me?, _html), do: []

  defp message_children(id, children, messages, cursor, is_me?, html) do
    CustomContainer.splice(
      Ids.message_children_div(id),
      mail_list(children, messages, cursor, is_me?, html),
      class: "message-list"
    )
  end

  defp date_string(date) do
    date
    |> DateTime.from_naive!("Etc/UTC")
    |> DateTime.to_iso8601()
  end
end
