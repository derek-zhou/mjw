defmodule MjwWeb.Landing do
  @moduledoc """
  I am the callback module for the landing page
  """

  use MjwWeb, :scene
  alias Mjw.Accounts
  alias Mjw.Accounts.User
  alias MjwWeb.Components.Landing

  @impl true
  def handle_post(%{"action" => "write"}, _token, %{user: %User{id: user_id}}) do
    {:redirect, ~p"/conversation/#{user_id}"}
  end

  @impl true
  def handle_post(%{"action" => "write"}, token, _session) do
    %User{id: user_id} = user = Accounts.create_user!()
    Accounts.update(token, user: user)
    {:redirect, ~p"/conversation/#{user_id}"}
  end

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def render(_) do
    %{
      "_title" => gettext("Welcome to Derek's DMail instance"),
      "_" => Landing.landing_page()
    }
  end
end
