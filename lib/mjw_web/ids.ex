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
  # end of common layout

  def dialog_container, do: "dialog-container"

  def landing_container, do: "landing-container"

  # used in compose
  def preview_text, do: "preview-text"

  def message_header, do: "message-header"

  # used in bridge
  def conversation_list, do: "conversation-list"
end
