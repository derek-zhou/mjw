defmodule MjwWeb.Components.Compose do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias Multiplex.{CustomAction, CustomContainer, CustomInput}
  alias Mjw.Messages.Message

  def edit_page(message) do
    CustomContainer.shadow(
      Ids.mail_editor(),
      [~p"/css/common.css", ~p"/css/dialog.css"],
      [
        message_header(message),
        edit_form(message)
      ],
      class: "content-text"
    )
  end

  def preview_page(message, html) do
    CustomContainer.shadow(
      Ids.mail_editor(),
      [~p"/css/common.css", ~p"/css/dialog.css"],
      [
        message_header(message),
        preview_pane(html),
        preview_toolbar()
      ],
      class: "content-text"
    )
  end

  defp edit_form(%Message{} = message) do
    {:form,
     [
       {:div,
        [
          {:div,
           [
             {:label, gettext("Subject")},
             {:input, nil, type: "text", name: "subject", value: message.subject, class: "long"}
           ], class: "line"},
          CustomInput.textarea("body", message.body,
            class: "editor",
            placeholder: gettext("Markdown syntax supported")
          )
        ], class: "form-body"},
       editor_toolbar(),
       CustomAction.stash("action", "preview"),
       CustomAction.post()
     ], method: "post"}
  end

  defp preview_pane(html) do
    [
      {:div, gettext("Draft preview: "), class: "preview-header"},
      CustomContainer.shadow(
        Ids.preview_text(),
        [~p"/css/common.css", ~p"/css/article.css"],
        html,
        class: "user-content"
      )
    ]
  end

  defp message_header(%Message{} = message) do
    CustomContainer.splice(
      Ids.message_header(),
      message_dates(message.inserted_at, message.updated_at)
    )
  end

  defp message_dates(nil, _) do
    {:div, gettext("Draft not saved"), class: "message-meta"}
  end

  defp message_dates(created, saved) do
    {:div,
     [
       gettext("Draft created: "),
       {:span, date_string(created), class: "meta-data"},
       " ",
       gettext("Draft last saved: "),
       {:span, date_string(saved), class: "meta-data"}
     ], class: "message-meta"}
  end

  defp preview_toolbar() do
    {:div,
     [
       {:a, post_button(), class: "button"},
       {:a, edit_button(), class: "button wait"}
     ], class: "toolbar"}
  end

  defp editor_toolbar() do
    {:div,
     [
       {:a, preview_button(), class: "button submit"},
       {:a, delete_button(), class: "button reset"}
     ], class: "toolbar"}
  end

  defp post_button() do
    [
      gettext("Post"),
      CustomAction.stash("action", "post"),
      CustomAction.post()
    ]
  end

  defp edit_button() do
    [
      gettext("Post"),
      CustomAction.stash("action", "post"),
      CustomAction.post()
    ]
  end

  defp preview_button() do
    [
      gettext("Post"),
      CustomAction.stash("action", "preview"),
      CustomAction.post()
    ]
  end

  defp delete_button() do
    [
      gettext("Delete"),
      CustomAction.stash("action", "delete"),
      CustomAction.post()
    ]
  end

  defp date_string(date), do: NaiveDateTime.to_string(date)
end
