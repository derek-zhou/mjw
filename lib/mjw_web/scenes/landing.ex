defmodule MjwWeb.Landing do
  @moduledoc """
  I am the callback module for the landing page
  """

  use MjwWeb, :scene
  alias MjwWeb.{Ids, Compose}

  alias MjwWeb.Components.Landing
  alias Mjw.Messages.Message

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def handle_post(%{"action" => "compose"}, _path_info, _token, _session) do
    m = %Message{}

    case Compose.boot(m) do
      {:ok, path} -> {:redirect, path}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def render(_) do
    %{
      "_title" => gettext("Welcome to Derek's FedMail instance"),
      Ids.inner_content() => Landing.landing_page()
    }
  end
end
