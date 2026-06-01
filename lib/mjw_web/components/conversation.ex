defmodule MjwWeb.Components.Conversation do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomContainer, CustomAction, Html}
  alias Mjw.Messages
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User

  def conversation_page(peer, user, tree, messages, cursor, html) do
    CustomContainer.shadow(
      Ids.mail_list(),
      [~p"/css/preflight.css", ~p"/css/conversation.css"],
      mail_list(tree, messages, cursor, peer, user, html),
      class: "content-text"
    )
  end

  defp mail_list(tree, messages, cursor, peer, user, html) do
    Enum.map(tree, fn {id, children} ->
      mail_list_node(id, children, messages, cursor, peer, user, html)
    end)
  end

  defp mail_list_node(id, children, messages, cursor, peer, user, html) do
    message = Map.get(messages, id)

    if should_skip?(message, peer.user_id == user.user_id) do
      []
    else
      [
        message_head(message, id == cursor, peer, user),
        message_detail(id, id == cursor, html),
        message_children(id, children, messages, cursor, peer, user, html)
      ]
    end
  end

  defp should_skip?(message, true) do
    Messages.message_status(message) == :draft && Messages.from_me?(message)
  end

  defp should_skip?(message, false) do
    Messages.message_status(message) == :draft && !Messages.from_me?(message)
  end

  defp message_head(%Message{id: id} = message, selected?, peer, user) do
    CustomContainer.splice(
      Ids.message_head_div(id),
      message_summary(message, selected?, peer, user),
      class: "message-head"
    )
  end

  defp message_summary(
         %Message{user_id: user_id} = message,
         selected?,
         %User{id: user_id, name: name},
         user
       ) do
    summary_line(message, name, selected?, user_id, user)
  end

  defp message_summary(
         %Message{user_id: user_id} = message,
         selected?,
         %User{id: peer_id},
         %User{
           id: user_id,
           name: name
         } = user
       ) do
    summary_line(message, name, selected?, peer_id, user)
  end

  defp summary_line(%Message{} = message, name, true, c_id, user) do
    [
      {:div, Html.escape(message.subject), class: subject_class(message, user)},
      {:div, Html.escape(name), class: "message-from"},
      {:div, date_string(message.updated_at), class: "message-date"},
      message_button(message, c_id)
    ]
  end

  defp summary_line(%Message{} = message, name, false, c_id, user) do
    [
      {:div,
       {:a,
        [
          Html.escape(message.subject),
          CustomAction.stash("action", "pick"),
          CustomAction.stash("message-id", to_string(message.id)),
          CustomAction.post()
        ]}, class: subject_class(message, user)},
      {:div, Html.escape(name), class: "message-from"},
      {:div, date_string(message.updated_at), class: "message-date"},
      message_button(message, c_id)
    ]
  end

  defp subject_class(%Message{} = message, user) do
    case Messages.unread?(message, user) do
      true -> "message-subject unread"
      false -> "message-subject"
    end
  end

  defp message_button(%Message{} = message, c_id) do
    if Messages.message_status(message) == :draft do
      {:a,
       [
         "\u{1F4DD}",
         CustomAction.get(~p"/conversation/#{c_id}?action=edit&target=#{message.id}")
       ], class: "message-action button"}
    else
      {:a,
       [
         "\u{21A9}",
         CustomAction.get(~p"/conversation/#{c_id}?action=reply&target=#{message.id}")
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

  defp message_children(_id, [], _message, _cursor, _peer, _user, _html), do: []

  defp message_children(id, children, messages, cursor, peer, user, html) do
    CustomContainer.splice(
      Ids.message_children_div(id),
      mail_list(children, messages, cursor, peer, user, html),
      class: "message-list"
    )
  end

  defp date_string(date) do
    date
    |> DateTime.from_naive!("Etc/UTC")
    |> DateTime.to_iso8601()
  end
end
