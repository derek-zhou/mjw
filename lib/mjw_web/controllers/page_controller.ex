defmodule MjwWeb.PageController do
  use MjwWeb, :controller

  require Logger

  alias Mjw.Accounts.User
  alias Mjw.Messages
  import Multiplex.Plugs, only: [update_session: 2]

  def index(conn, _params) do
    case Map.fetch(get_session(conn), :user) do
      :error ->
        redirect(conn, to: ~p"/landing")

      {:ok, %User{id: 1}} ->
        conversations = Messages.list_conversations()
        first = if conversations == [], do: 1, else: hd(conversations)

        conn
        |> update_session(conversations: conversations)
        |> redirect(to: ~p"/conversation/#{first}")

      {:ok, %User{id: user_id}} ->
        redirect(conn, to: ~p"/conversation/#{user_id}")
    end
  end
end
