defmodule MjwWeb.Ids do
  @moduledoc """
  Common String ids across modules
  """

  # used in common_layout
  def flash_info_div, do: "flash-info-div"

  def flash_error_div, do: "flash-error-div"

  def page_header, do: "page-header"

  def inner_content, do: "inner-content"

  def page_footer, do: "page-footer"

  def header_toolbar, do: "header_toolbar"

  # used in compose and config
  def dialog_container, do: "dialog-container"

  # used in landing
  def landing_container, do: "landing-container"

  # used in compose
  def mail_editor, do: "mail-editor"

  def preview_text, do: "preview-text"

  def message_header, do: "message-header"

  # used in bridge
  def conversation_list, do: "conversation-list"

  # used in conversation
  def mail_list, do: "mail-list"

  def message_head_div(id), do: "message-head-#{id}"

  def message_text_div(id), do: "message-text-#{id}"

  def message_children_div(id), do: "message-children-#{id}"
end
