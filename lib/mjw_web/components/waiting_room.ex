defmodule MjwWeb.Components.WaitingRoom do
  use MjwWeb, :component

  alias MjwWeb.Ids
  alias MjwWeb.Components.Misc
  alias Multiplex.{CustomContainer, CustomInput, CustomAction}
  alias Mjw.Accounts.User
  alias Mjw.Remark

  def waiting_room_page(%{
        host: %User{id: host_id},
        guest: guest,
        user: %User{id: user_id},
        status: status,
        remarks: remarks,
        flash_info: info,
        flash_error: error
      }) do
    {:div,
     CustomContainer.splice(
       Ids.pane(0),
       [
         Misc.flash_info(info),
         Misc.flash_error(error),
         if(guest && user_id == host_id && status == :init, do: host_action_bar()),
         if(guest && user_id != host_id && status == :attested, do: guest_action_bar()),
         remark_list(remarks, user_id),
         remark_editor(),
         waiting_room_help()
       ],
       class: ["pane", "pane1of1"]
     ), class: "viewport"}
  end

  defp remark_list(remarks, is_host?) do
    CustomContainer.shadow(
      Ids.message_list_pane(),
      [~p"/css/common.css", ~p"/css/conversation.css"],
      remarks
      |> Enum.reverse()
      |> Enum.map(&remark_item(&1, is_host?)),
      class: "section"
    )
  end

  defp remark_item(%Remark{id: id, timestamp: date, from: who, message: html}, user_id) do
    item_classes =
      cond do
        user_id == who -> ["message-head", "from-me"]
        true -> ["message-head", "from-other"]
      end

    CustomContainer.splice(
      Ids.message_item(id),
      [
        {:div,
         [
           Misc.local_date(date),
           if(user_id == who, do: gettext(", I wrote:"), else: gettext(", they wrote:"))
         ], class: item_classes},
        Misc.html_message(html, Ids.preview_text(id))
      ],
      class: "section"
    )
  end

  defp remark_editor() do
    CustomContainer.shadow(
      Ids.editor_pane(),
      [~p"/css/common.css", ~p"/css/editor.css"],
      {:form, chat_editor_form()},
      class: "section"
    )
  end

  defp chat_editor_form() do
    [
      CustomInput.textarea("content", "",
        placeholder: gettext("Markdown syntax supported"),
        autofocus: true
      ),
      {:div, chat_editor_form_toolbar(), class: ["toolbar", "main"]},
      CustomAction.stash("action", "remark"),
      CustomAction.post()
    ]
  end

  defp chat_editor_form_toolbar() do
    [
      CustomInput.image("file", gettext("Image"), class: "upload button"),
      CustomInput.file("file", gettext("File"), class: "upload button"),
      {:input, nil, value: gettext("Submit"), type: "submit", class: "button"}
    ]
  end

  defp host_action_bar() do
    {:div,
     [
       Misc.action_button(gettext("Attest the guest"), "attest"),
       Misc.action_button(gettext("Reject the guest"), "reject")
     ], class: "action-bar"}
  end

  defp guest_action_bar() do
    {:div,
     [
       Misc.action_button(gettext("Accept the attestation"), "accept"),
       Misc.action_button(gettext("Reject the attestation"), "reject")
     ], class: "action-bar"}
  end

  defp waiting_room_help() do
    {:p,
     gettext("""
     Each user has one waiting room. The room serve 2 purposes: 1, to have an off-the-record
     chat with another user, and 2, to attest that the other user is the same user on another
     device.
     """), class: "footnote"}
  end
end
