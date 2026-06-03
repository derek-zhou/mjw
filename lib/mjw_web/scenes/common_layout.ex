defmodule MjwWeb.CommonLayout do
  @moduledoc """
  I am the callback module for the common lahyout for most of pages
  """

  use MjwWeb, :scene

  alias Multiplex.{Html, Scene, CustomContainer, CustomAction}
  alias MjwWeb.{Ids, Compose}
  alias Mjw.Messages.Message
  alias Mjw.Accounts.User

  defstruct template: nil,
            user: nil

  @impl true
  def handle_load(_params, _path_info, _token, session) do
    {:ok, %__MODULE__{user: session[:user]}}
  end

  @impl true
  def handle_post(%{"action" => "compose"}, _path_info, _token, _session) do
    m = %Message{}

    case Compose.boot(m) do
      {:ok, path} -> {:redirect, path}
      {:error, reason} -> {:error, reason}
    end
  end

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
       {:div, header_toolbar(), class: "toolbox"}
     ], class: "navbar"}
  end

  defp header_logo(link) do
    {:a,
     [
       {:img, nil, src: ~p"/images/mjw_logo.png", alt: "Mails Just Work"},
       {:h2, gettext("Mails Just Work")}
     ], href: link}
  end

  defp header_toolbar() do
    [
      {:a,
       [
         "\u{1F4DD}",
         CustomAction.stash("action", "compose"),
         CustomAction.post(~p"/common")
       ], class: "button"},
      {:a, "\u{1F527}", href: ~p"/config", class: "button"}
    ]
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
