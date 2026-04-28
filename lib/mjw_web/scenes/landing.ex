defmodule MjwWeb.Landing do
  @moduledoc """
  I am the callback module for the landing page
  """

  use MjwWeb, :scene
  alias MjwWeb.Ids

  alias MjwWeb.Components.Landing

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def render(_) do
    %{
      "_title" => gettext("Welcome to Derek's FedMail instance"),
      Ids.inner_content() => Landing.landing_page()
    }
  end
end
