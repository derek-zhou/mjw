defmodule MjwWeb.Landing do
  @moduledoc """
  I am the callback module for the landing page
  """

  use MjwWeb, :scene
  alias MjwWeb.Ids

  @impl true
  def render(_) do
    %{
      "_title" => gettext("Welcome, Stranger"),
      Ids.inner_content() => []
    }
  end
end
