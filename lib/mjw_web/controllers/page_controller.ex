defmodule MjwWeb.PageController do
  use MjwWeb, :controller

  require Logger

  alias Mjw.Stasher
  alias Mjw.Accounts.User

  def index(conn, _params) do
    case Map.fetch(get_session(conn), :user) do
      :error -> redirect(conn, to: ~p"/landing")
      {:ok, %User{id: 0}} -> redirect(conn, to: ~p"/bridge")
      {:ok, %User{id: user_id}} -> redirect(conn, to: ~p"/conversation/#{user_id}")
    end
  end

  def preflight(conn, _params) do
    conn
    |> put_resp_header("cache-control", "public, max-age=86400")
    |> put_resp_header("access-control-allow-methods", "POST, GET")
    |> put_resp_header("access-control-allow-headers", "Accept, Content-Type")
    |> put_resp_header("access-control-max-age", "86400")
    |> send_resp(:no_content, "")
  end

  def post(conn, %{"subject" => subject, "body" => body, "message-id" => id} = m) do
    handle =
      %{subject: subject, body: body, peer_id: id, in_reply_to: m["in-reply-to"]}
      |> Stasher.remember()
      |> Base.url_encode64()

    redirect(conn, to: ~p"/retrieve/#{handle}")
  end
end
