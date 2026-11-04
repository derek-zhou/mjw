defmodule MjwWeb.PageController do
  use MjwWeb, :controller

  require Logger

  alias Mjw.Accounts.User
  alias Mjw.Messages

  def index(conn, _params) do
    case Map.fetch(get_session(conn), :user) do
      :error ->
        redirect(conn, to: ~p"/landing")

      {:ok, %User{id: 1}} ->
        user_id = Messages.last_conversation_id()
        redirect(conn, to: ~p"/conversation/#{user_id}")

      {:ok, %User{id: user_id}} ->
        redirect(conn, to: ~p"/conversation/#{user_id}")
    end
  end
end
