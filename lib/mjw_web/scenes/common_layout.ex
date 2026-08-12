defmodule MjwWeb.CommonLayout do
  @moduledoc """
  I am the callback module for the common lahyout for most of pages
  """

  use MjwWeb, :scene

  alias Multiplex.{Html, Scene, CustomContainer}
  alias MjwWeb.{Ids, Compose, SuperCompose}
  alias Mjw.Messages.Message
  alias Mjw.Accounts
  alias Mjw.Accounts.User

  defstruct template: nil,
            user: nil

  @impl true
  def handle_load(_params, _path_info, _token, session) do
    {:ok, %__MODULE__{user: session[:user]}}
  end

  @impl true
  def handle_post(%{"action" => "compose"}, _path_info, _token, %{user: %User{id: 1}}) do
    %Message{} |> SuperCompose.boot() |> maybe_redirect()
  end

  @impl true
  def handle_post(%{"action" => "compose"}, _path_info, _token, %{user: _user}) do
    %Message{} |> Compose.boot() |> maybe_redirect()
  end

  @impl true
  def handle_post(%{"action" => "compose"}, _path_info, _token, _session) do
    case Accounts.get_user(1) do
      nil ->
        {:error, :forbidden}

      _user ->
        _user = Accounts.create_user!()
        %Message{} |> Compose.boot() |> maybe_redirect()
    end
  end

  defp maybe_redirect({:ok, path}), do: {:redirect, path}
  defp maybe_redirect(error), do: error

  @impl true
  def render(assigns) do
    {:html,
     [
       head: html_head(),
       body: html_body(assigns)
     ], lang: "en"}
  end

  defp html_head() do
    [
      {:meta, nil, charset: "utf-8"},
      {:meta, nil, name: "viewport", content: "width=device-width, initial-scale=1.0"},
      # leave title empty for later layers
      {:title, ""},
      Html.styles([~p"/css/preflight.css", ~p"/css/app.css"]),
      {:script, [], type: "module", src: ~p"/js/multiplex.js"}
    ]
  end

  defp footer() do
    [
      {:div, {:a, ""}, class: "nav"},
      {:div,
       [
         "© ",
         {:a, "roastidio.us", href: "https://blog.roastidio.us"},
         ", 2026"
       ], class: "copyright"}
    ]
  end

  defp header(%__MODULE__{user: user}) do
    {:div,
     [
       {:div, header_logo(logo_link(user)), class: "logo"},
       CustomContainer.splice(Ids.header_toolbar(), [], class: "toolbox")
     ], class: "navbar"}
  end

  defp header_logo(link) do
    {:a,
     [
       {:img, nil, src: ~p"/images/mjw_logo.png", alt: "Mails Just Work"},
       {:h2, gettext("Mails Just Work")}
     ], href: link}
  end

  defp logo_link(nil), do: ~p"/landing"
  defp logo_link(%User{id: 1}), do: ~p"/bridge"
  defp logo_link(%User{id: id}), do: ~p"/conversation/#{id}"

  defp html_viewport(assigns) do
    [
      CustomContainer.shadow(
        Ids.page_header(),
        [~p"/css/preflight.css", ~p"/css/profile.css"],
        header(assigns),
        class: "header"
      ),
      CustomContainer.splice(Ids.inner_content(), [], class: "content"),
      CustomContainer.splice(Ids.page_footer(), footer(), class: "footer")
    ]
  end

  defp html_body(assigns) do
    [
      CustomContainer.shadow(Ids.flash_info_div(), ~p"/css/alert.css", []),
      CustomContainer.shadow(Ids.flash_error_div(), ~p"/css/alert.css", []),
      {:div, html_viewport(assigns), class: "viewport"}
    ]
  end
end
