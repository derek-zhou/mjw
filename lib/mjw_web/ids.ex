defmodule MjwWeb.Ids do
  @moduledoc """
  Common String ids across modules
  """

  # panes
  def pane(id), do: "pane-#{id}"

  # used in landing
  def landing_container, do: "landing-container"

  # used in conversation
  def flash_info_div, do: "flash-info-div"

  def flash_error_div, do: "flash-error-div"

  def message_list_pane, do: "message-list"

  def editor_pane, do: "editor-pane"

  def message_item(id), do: "message-item-#{id}"

  def preview_text(id), do: "preview-text-#{id}"

  def editor_segment(id), do: "editor-segment-#{id}"

  def editor_segment_text(id), do: "editor-segment-text-#{id}"
end
