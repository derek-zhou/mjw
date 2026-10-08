defmodule MjwWeb.CommonLayout do
  @moduledoc """
  I am the callback module for the common lahyout for most of pages
  """

  use MjwWeb, :scene

  alias Multiplex.{Html, Scene, CustomContainer}
  alias MjwWeb.{Ids, Compose}
  alias MjwWeb.Components.App
  alias Mjw.Messages.Message
  alias Mjw.{Accounts, Messages}
  alias Mjw.Accounts.User

  defstruct template: nil,
            user: nil

  @impl true
  def handle_load(_arg, _params, _token, session) do
    {:ok, %__MODULE__{user: session[:user]}}
  end

  @impl true
  def handle_post(
        %{"action" => "compose", "conversation_id" => str},
        _token,
        %{user: _user}
      ) do
    with {user_id, ""} <- Integer.parse(str),
         %User{} = user <- Accounts.get_user(user_id),
         {:ok, path} <- Compose.boot(%Message{user_id: user_id, user: user}) do
      {:redirect, path}
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :bad_request}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "compose"},
        _token,
        %{user: %User{id: user_id} = user}
      ) do
    case Compose.boot(%Message{user_id: user_id, user: user}) do
      {:ok, path} -> {:redirect, path}
      error -> error
    end
  end

  @impl true
  def handle_post(%{"action" => "compose"}, token, _session) do
    user = Accounts.create_user!()
    Accounts.update(token, user: user)

    case Compose.boot(%Message{user_id: user.id, user: user}) do
      {:ok, path} -> {:redirect, path}
      error -> error
    end
  end

  @impl true
  def handle_post(
        %{"action" => "reply", "target" => str},
        _token,
        %{user: _user}
      ) do
    with {id, ""} <- Integer.parse(str),
         %Message{} = message <- Messages.get_message_with_user(id),
         reply <- Messages.reply_message(message),
         {:ok, path} <- Compose.boot(reply) do
      {:redirect, path}
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :bad_request}
    end
  end

  @impl true
  def handle_post(
        %{"action" => "edit", "target" => str},
        _token,
        %{user: _user}
      ) do
    with {id, ""} <- Integer.parse(str),
         %Message{} = message <- Messages.get_message_with_user(id),
         {:ok, path} <- Compose.boot(message) do
      {:redirect, path}
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :bad_request}
    end
  end

  @impl true
  def handle_post(_params, _token, _session), do: {:error, :bad_request}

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
       CustomContainer.splice(Ids.header_toolbar(), App.config_toolbar(), class: "toolbox")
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
  defp logo_link(%User{id: 1}), do: ~p"/"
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
