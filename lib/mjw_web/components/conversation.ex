defmodule MjwWeb.Components.Conversation do
  use MjwWeb, :component

  alias Mjw.{Accounts, Messages, MultiMd}
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User
  alias MjwWeb.Ids
  alias MjwWeb.Components.Misc
  alias Cinemux.{CustomContainer, CustomAction, CustomInput}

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
    is_host? = Accounts.is_host?(user)

    # 1 pane, just message lists
    {:div,
     CustomContainer.splice(
       Ids.pane(0),
       [
         Misc.flash_info(info),
         Misc.flash_error(error),
         if(is_host?, do: host_action_bar(true, previous, next)),
         unless(is_host?, do: guest_action_bar(true, user)),
         message_list(user, order, messages, cursor, html),
         message_list_help()
       ],
       class: ["pane", "pane1of1"]
     ), class: "viewport"}
  end

  def conversation_page(%{
        editor: editor,
        editor_clean?: editor_clean?,
        draft: draft,
        flash_info: info,
        flash_error: error,
        order: []
      }) do
    # 1 pane, just message editor
    {:div,
     CustomContainer.splice(
       Ids.pane(0),
       [
         Misc.flash_info(info),
         Misc.flash_error(error),
         message_editor(editor),
         editor_toolbar(editor, editor_clean?, Messages.is_profile?(draft)),
         editor_help()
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
        draft: draft,
        order: order,
        messages: messages,
        cursor: cursor,
        previous: previous,
        next: next,
        html: html
      }) do
    is_host? = Accounts.is_host?(user)

    # 2 panes, editor and message list
    {:div,
     [
       CustomContainer.splice(
         Ids.pane(0),
         [
           Misc.flash_info(info),
           Misc.flash_error(error),
           message_editor(editor),
           editor_toolbar(editor, editor_clean?, Messages.is_profile?(draft)),
           editor_help()
         ],
         class: ["pane", "pane1of2"]
       ),
       CustomContainer.splice(
         Ids.pane(1),
         [
           if(is_host?, do: host_action_bar(false, previous, next)),
           unless(is_host?, do: guest_action_bar(false, user)),
           message_list(user, order, messages, cursor, html),
           message_list_help()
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
           Misc.local_date(date),
           if(from_me?, do: gettext(", I wrote:"), else: gettext(", they wrote:")),
           CustomAction.stash("action", "pick"),
           CustomAction.stash("message_id", id),
           CustomAction.post()
         ], class: item_classes},
        Misc.html_message(html, Ids.preview_text(id), on_cursor?)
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

  defp host_action_bar(true, previous, next) do
    {:div,
     [
       Misc.navi_button("◀", previous && ~p"/conversation/#{previous}"),
       Misc.action_button(gettext("Write a new letter"), "write"),
       Misc.action_button(gettext("Edit the guest profile"), "profile"),
       Misc.navi_button("▶", next && ~p"/conversation/#{next}")
     ], class: "action-bar"}
  end

  defp host_action_bar(false, previous, next) do
    {:div,
     [
       Misc.navi_button("◀", previous && ~p"/conversation/#{previous}"),
       Misc.navi_button("▶", next && ~p"/conversation/#{next}")
     ], class: "action-bar"}
  end

  defp guest_action_bar(editor_closed?, %User{id: user_id}) do
    {:div,
     [
       Misc.action_button(gettext("Write a new letter"), editor_closed? && "write"),
       Misc.navi_button(gettext("My waiting room"), ~p"/waiting_room/#{user_id}")
     ], class: "action-bar"}
  end

  defp editor_toolbar(
         %MultiMd{cursor: cursor, segments: segments, order: order},
         editor_clean?,
         is_profile?
       ) do
    save_button = Misc.action_button(gettext("save"), "save")
    send_button = Misc.action_button(gettext("send"), "send")
    close_button = Misc.danger_button(gettext("close"), "discard")
    delete_button = Misc.danger_button(gettext("delete"), "delete")

    toolbar =
      cond do
        is_profile? && editor_clean? -> [close_button]
        is_profile? -> [save_button, close_button]
        order == [cursor] && segments[cursor] == "" -> [delete_button]
        editor_clean? -> [send_button, close_button]
        true -> [save_button, close_button]
      end

    {:div, toolbar, class: "toolbar"}
  end

  defp segment_toolbar() do
    {:div,
     [
       Misc.action_button("➕", "insert_after"),
       Misc.action_button("🔺", "move_up"),
       Misc.action_button("🔻", "move_down")
     ], class: ["toolbar", "compact"]}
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
    Misc.html_message(
      html,
      Ids.editor_segment_text(id),
      true,
      [
        CustomAction.stash("action", "set_cursor"),
        CustomAction.stash("value", id),
        CustomAction.post()
      ]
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
         placeholder: gettext("Markdown syntax supported"),
         autofocus: true
       ),
       segment_toolbar()
     ], class: "editor-wrapper"}
  end

  defp message_list_help() do
    {:details,
     [
       {:summary, gettext("What is it?")},
       {:p,
        gettext("""
        The message list contains all messages between you and the
        host in reverse chronological order, subjected to visibility
        restrictions. There are 2 kinds of messages:
        """)},
       {:ul,
        [
          {:li, gettext("Messages that are sent. They cannot be re-edited.")},
          {:li,
           gettext("""
           Messages that are in drafting. They are not hidden from the other party.
           """)}
        ]},
       {:p,
        gettext("""
        Only one message is shown in full at any given time. Click the
        head of any message to show it, and if the message is still in
        drafting and the editing pane is not already opened, the draft
        will be loaded into the editor.
        """)}
     ]}
  end

  defp editor_help() do
    {:details,
     [
       {:summary, gettext("What is it?")},
       {:p,
        gettext("""
        The editor shows the draft under editing. Editing is done
        paragraph by paragraph; A subset of Markdown syntax is
        supported. The paragraph under editing is shown in textarea in
        source form; All other paragrahs are shown as HTML.
        """)},
       {:ul,
        [
          {:li, gettext("Click each paragragh to edit a different paragragh")},
          {:li, gettext("Click outside the textarea will notify the server of your editing")},
          {:li,
           gettext("""
           A mini-toolbar under the textarea allow you to insert a new
           paragragh or rearrange paragraphs
           """)},
          {:li, gettext("To delete a paragragh, just delete all text in it")}
        ]},
       {:p,
        gettext("""
        The main toolbar will show you relvant actions such as "send",
        "save", "delete", or "close" based on editor states. A draft
        will never be sent and visible to the other party, until you
        click the "send" button. "save" will update the draft in place
        and will be automatic if you left the editor for extended
        period of time.
        """)}
     ]}
  end
end
