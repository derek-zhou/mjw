defmodule MjwWeb.Ids do
  @moduledoc """
  Common String ids across modules
  """

  # used in landing
  def landing_container, do: "landing-container"

  # used in conversation
  def flash_info_div, do: "flash-info-div"

  def flash_error_div, do: "flash-error-div"

  def message_list_pane, do: "message-list"

  def editor_pane, do: "editor-pane"

  def message_head_div(id), do: "message-head-#{id}"

  def message_text_div(id), do: "message-text-#{id}"

  def message_children_div(id), do: "message-children-#{id}"
end
