defmodule MjwWeb.PageController do
  use MjwWeb, :controller

  require Logger

  alias Mjw.Accounts.User
  alias Mjw.Messages.Message
  alias MjwWeb.Compose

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

  def post(conn, %{"Subject" => subject, "Body" => body, "Message-ID" => id} = params) do
    # refer is not validated stored as a string for now
    m = %Message{subject: subject, body: body, refer: params["In-Reply-To"], external_id: id}

    case Compose.boot(m) do
      {:ok, path} -> redirect(conn, to: path)
      {:error, reason} -> send_resp(conn, :bad_request, inspect(reason))
    end
  end

  def compose(conn, _params) do
    case Compose.boot(%Message{}) do
      {:ok, path} -> redirect(conn, to: path)
      {:error, reason} -> send_resp(conn, :bad_request, inspect(reason))
    end
  end
end
