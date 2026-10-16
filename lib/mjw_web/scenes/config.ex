defmodule MjwWeb.Config do
  @moduledoc """
  I am the callback module for the config page
  """

  use MjwWeb, :scene
  alias MjwWeb.Ids

  alias Mjw.{Accounts, Messages}
  alias Mjw.Accounts.User
  alias MjwWeb.Components.{App, Config}

  defstruct template: nil,
            user: nil,
            flash_error: nil

  @impl true
  def previous(), do: MjwWeb.CommonLayout

  @impl true
  def handle_load(_arg, _params, _token, %{user: user}) do
    {:ok, %__MODULE__{user: user}}
  end

  @impl true
  def handle_load(_arg, _params, _token, _session), do: {:ok, %__MODULE__{}}

  @impl true
  def handle_post(
        %{"action" => "save", "name" => name, "fed_mail" => fed_mail},
        token,
        %{user: user}
      ) do
    update_user(token, user, name, fed_mail)
  end

  @impl true
  def handle_post(
        %{"action" => "save", "name" => name, "fed_mail" => fed_mail},
        token,
        _session
      ) do
    update_user(token, Accounts.create_user!(), name, fed_mail)
  end

  @impl true
  def handle_post(%{"action" => "cancel"}, _token, %{user: user}) do
    {:redirect, homepage(user)}
  end

  @impl true
  def handle_post(%{"action" => "cancel"}, _token, _session) do
    {:redirect, ~p"/landing"}
  end

  defp homepage(%User{id: 1}) do
    user_id = Messages.last_conversation_id()
    ~p"/conversation/#{user_id}"
  end

  defp homepage(%User{id: user_id}), do: ~p"/conversation/#{user_id}"

  defp update_user(token, user, name, fed_mail) do
    case Accounts.update_user(user, %{name: name, fed_mail: fed_mail}) do
      {:ok, user} ->
        Accounts.update(token, user: user)
        {:redirect, homepage(user)}

      {:error, _} ->
        {:ok, flash_error(dgettext("error", "Update failed"))}
    end
  end

  @impl true
  def render(%__MODULE__{template: :flash, flash_error: error}) do
    %{Ids.flash_error_div() => App.flash(:error, error)}
  end

  @impl true
  def render(%__MODULE__{user: %User{name: name} = user}) do
    %{
      "_title" => gettext("Configuration for ") <> name,
      Ids.inner_content() => Config.config_page(user)
    }
  end

  @impl true
  def render(%__MODULE__{user: nil}) do
    %{
      "_title" => gettext("Welcome, stranger"),
      Ids.inner_content() => Config.config_page(nil)
    }
  end

  defp flash_error(message), do: %__MODULE__{template: :flash, flash_error: message}
end
