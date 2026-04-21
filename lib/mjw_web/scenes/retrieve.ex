defmodule MjwWeb.Retrieve do
  @moduledoc """
  I am the callback module for the retrieve page
  """

  use MjwWeb, :scene
  alias MjwWeb.Ids
  alias Mjw.{Messages, Stasher}

  defstruct template: nil,
            user: nil,
            message: nil,
            html: "",
            flash_error: nil,
            flash_info: nil

  @impl true
  def handle_load(%{"handle" => handle}, _path_info, %{user: user}) do
    with {:ok, key} <- Base.url_decode64(handle),
         {:ok, m} <- Stasher.retrieve(key),
         {:ok, html} <- Messages.preview_body(m.body) do
      {:ok, %__MODULE__{user: user, message: m, html: html}}
    else
      {:error, :expired} ->
        {:ok, flash_error(dgettext("errors", "message expired"))}

      {:error, :markdown_syntax} ->
        {:ok, flash_error(dgettext("errors", "Illegal Markdown syntax"))}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason))}

      e ->
        {:ok, flash_error(inspect(e))}
    end
  end

  @impl true
  def handle_load(_params, _path_info, _session) do
    {:error, :unauthorized}
  end

  @impl true
  def handle_post(%{"action" => "post", "handle" => handle}, _path_info, %{user: user}) do
    with {:ok, key} <- Base.url_decode64(handle),
         {:ok, m} <- Stasher.retrieve(key),
         {:ok, m} <- Messages.create_draft(m, user),
         {:ok, _m} <- Messages.post_message(m, user) do
      {:ok, flash_info(gettext("message posted")), []}
    else
      {:error, :expired} ->
        {:ok, flash_error(dgettext("errors", "message expired")), []}

      {:error, :markdown_syntax} ->
        {:ok, flash_error(dgettext("errors", "Illegal Markdown syntax")), []}

      {:error, reason} ->
        {:ok, flash_error(inspect(reason)), []}

      e ->
        {:ok, flash_error(inspect(e)), []}
    end
  end

  @impl true
  def handle_post(_params, _path_info, _session) do
    {:ok, flash_error(dgettext("errors", "Only a user can post a message"))}
  end

  defp flash_error(message) do
    %__MODULE__{template: :flash, flash_error: message}
  end

  defp flash_info(message) do
    %__MODULE__{template: :flash, flash_info: message}
  end

  @impl true
  def render(_) do
    %{
      "_title" => gettext("Welcome, Stranger"),
      Ids.inner_content() => []
    }
  end
end
