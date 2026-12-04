defmodule MjwWeb.Components.Conversation do
  use MjwWeb, :component

  alias Mjw.{Accounts, Messages, MultiMd}
  alias Mjw.Messages.Message
  alias MjwWeb.Ids
  alias Multiplex.{CustomContainer, CustomAction, CustomInput}

  defp flash_info(inner) do
    div = {:div, [inner, CustomAction.clear(Ids.flash_info_div())], class: "alert alert-info"}

    CustomContainer.shadow(
      Ids.flash_info_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      if(inner, do: div)
    )
  end

  defp flash_error(inner) do
    div = {:div, [inner, CustomAction.clear(Ids.flash_error_div())], class: "alert alert-error"}

    CustomContainer.shadow(
      Ids.flash_error_div(),
      [~p"/css/common.css", ~p"/css/alert.css"],
      if(inner, do: div)
    )
  end

  def conversation_page(%{
        user: user,
        editor: nil,
        flash_info: info,
        flash_error: error,
        previous: previous,
        next: next,
        order: order,
        messages: messages,
        cursor: cursor,
        html: html
      }) do
    # 1 pane, just message lists
    {:div,
     CustomContainer.splice(
       Ids.pane(0),
       [
         flash_info(info),
         flash_error(error),
         action_bar(true, previous, next),
         message_list(user, order, messages, cursor, html)
       ],
       class: ["pane", "pane1of1"]
     ), class: "viewport"}
  end

  def conversation_page(%{
        editor: editor,
        editor_clean?: editor_clean?,
        flash_info: info,
        flash_error: error,
        order: []
      }) do
    # 1 pane, just message editor
    {:div,
     CustomContainer.splice(
       Ids.pane(0),
       [
         flash_info(info),
         flash_error(error),
         message_editor(editor),
         editor_toolbar(editor, editor_clean?)
       ],
       class: ["pane", "pane1of1"]
     ), class: "viewport"}
  end

  def conversation_page(%{
        flash_info: info,
        flash_error: error,
        user: user,
        editor: editor,
        editor_clean?: editor_clean?,
        order: order,
        messages: messages,
        cursor: cursor,
        previous: previous,
        next: next,
        html: html
      }) do
    # 2 panes, editor and message list
    {:div,
     [
       CustomContainer.splice(
         Ids.pane(0),
         [
           flash_info(info),
           flash_error(error),
           message_editor(editor),
           editor_toolbar(editor, editor_clean?)
         ],
         class: ["pane", "pane1of2"]
       ),
       CustomContainer.splice(
         Ids.pane(1),
         [
           action_bar(false, previous, next),
           message_list(user, order, messages, cursor, html)
         ],
         class: ["pane", "pane2of2"]
       )
     ], class: "viewport"}
  end

  defp message_list(user, order, messages, cursor, html) do
    is_host? = Accounts.is_host?(user)

    CustomContainer.shadow(
      Ids.message_list_pane(),
      [~p"/css/common.css", ~p"/css/conversation.css"],
      Enum.map(order, &message_item(messages[&1], html, &1 == cursor, is_host?)),
      class: "section"
    )
  end

  defp message_item(%Message{updated_at: date, id: id} = message, html, on_cursor?, is_host?) do
    is_draft? = Messages.message_status(message) == :draft
    from_me? = if Messages.from_me?(message), do: is_host?, else: !is_host?
    item_classes = item_classes(is_draft?, from_me?)

    CustomContainer.splice(
      Ids.message_item(id),
      [
        {:div,
         [
           {:"local-date", date_string(date)},
           if(from_me?, do: gettext(", I wrote:"), else: gettext(", they wrote:")),
           CustomAction.stash("action", "pick"),
           CustomAction.stash("message_id", id),
           CustomAction.post()
         ], class: item_classes},
        maybe_show_html(on_cursor?, html, id)
      ],
      class: section_classes(on_cursor?)
    )
  end

  defp section_classes(on_cursor?) do
    add_cursor_class(["section"], on_cursor?)
  end

  defp item_classes(is_draft?, from_me?) do
    ["message-head"]
    |> add_draft_class(is_draft?)
    |> add_direction_class(from_me?)
  end

  defp add_draft_class(classes, false), do: ["mailed" | classes]
  defp add_draft_class(classes, true), do: ["draft" | classes]

  defp add_direction_class(classes, false), do: ["from-other" | classes]
  defp add_direction_class(classes, true), do: ["from-me" | classes]

  defp add_cursor_class(classes, false), do: ["unselected" | classes]
  defp add_cursor_class(classes, true), do: ["selected" | classes]

  defp maybe_show_html(show?, html, id) do
    CustomContainer.shadow(
      Ids.preview_text(id),
      [~p"/css/common.css", ~p"/css/article.css"],
      if(show?, do: {:div, html, class: "html-container"})
    )
  end

  defp date_string(date) do
    date
    |> DateTime.from_naive!("Etc/UTC")
    |> DateTime.to_iso8601()
  end

  defp navi_button(text, target) do
    href = target != nil && ~p"/conversation/#{target}"
    {:a, text, href: href, disabled: target == nil, class: "button"}
  end

  defp action_button(text, action) do
    {:button,
     [
       text,
       if(action, do: CustomAction.stash("action", action)),
       if(action, do: CustomAction.post())
     ], disabled: !action, class: "button"}
  end

  defp danger_button(text, action) do
    {:button,
     [
       text,
       if(action, do: CustomAction.stash("action", action)),
       if(action, do: CustomAction.post())
     ], disabled: !action, class: ["button", "danger"]}
  end

  defp action_bar(editor_closed?, previous, next) do
    {:div,
     [
       navi_button("◀", previous),
       action_button(gettext("Write a new letter"), editor_closed? && "write"),
       navi_button("▶", next)
     ], class: "action-bar"}
  end

  defp editor_toolbar(%MultiMd{cursor: cursor, segments: segments, order: order}, editor_clean?) do
    save_button = action_button(gettext("save"), "save")
    send_button = action_button(gettext("send"), "send")
    close_button = danger_button(gettext("close"), "discard")
    delete_button = danger_button(gettext("delete"), "delete")
    empty? = order == [cursor] && segments[cursor] == ""

    {:div,
     [
       unless(empty?, do: if(editor_clean?, do: send_button, else: save_button)),
       if(empty?, do: delete_button, else: close_button)
     ], class: "toolbar"}
  end

  defp segment_toolbar() do
    {:div,
     [
       action_button("➕", "insert_after"),
       action_button("🔺", "move_up"),
       action_button("🔻", "move_down")
     ], class: "toolbar"}
  end

  defp message_editor(%MultiMd{order: order, cursor: cursor, segments: segments, htmls: htmls}) do
    CustomContainer.shadow(
      Ids.editor_pane(),
      [~p"/css/common.css", ~p"/css/editor.css"],
      Enum.map(order, &editor_segment(&1, cursor == &1, segments[&1], htmls[&1])),
      class: "section"
    )
  end

  defp editor_segment(id, on_cursor?, text, html) do
    CustomContainer.splice(
      Ids.editor_segment(id),
      editor_segment_inner(id, on_cursor?, text, html),
      class: "section"
    )
  end

  defp editor_segment_inner(id, false, _text, html) do
    CustomContainer.shadow(
      Ids.editor_segment_text(id),
      [~p"/css/common.css", ~p"/css/article.css"],
      {:div,
       [
         html,
         CustomAction.stash("action", "set_cursor"),
         CustomAction.stash("value", id),
         CustomAction.post()
       ], class: "html-container"}
    )
  end

  defp editor_segment_inner(id, true, text, _html) do
    {:div,
     [
       CustomInput.textarea(
         Ids.editor_segment_text(id),
         [
           text,
           CustomAction.stash("action", "replace_with"),
           CustomAction.post()
         ],
         autofocus: true
       ),
       segment_toolbar()
     ]}
  end
end
