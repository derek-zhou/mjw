defmodule Mjw.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  # please note that the user 1 is hardcoded as me
  schema "users" do
    field :fed_mail, :string
    field :name, :string

    timestamps()
  end

  @doc false
  def changeset(user, attrs) do
    user
    |> cast(attrs, [:fed_mail, :name])
    |> normalize_name()
    |> normalize_fed_mail()
    |> validate_length(:name, min: 1, max: 255, count: :bytes)
    |> validate_length(:fed_mail, min: 10, max: 255, count: :bytes)
  end

  defp normalize_name(changes) do
    case get_change(changes, :name) do
      nil -> changes
      name -> put_change(changes, :name, String.trim(name))
    end
  end

  defp normalize_fed_mail(changes) do
    case get_change(changes, :fed_mail) do
      nil ->
        changes

      fed_mail ->
        fed_mail =
          fed_mail
          |> URI.parse()
          |> fill_host()
          |> force_fields()
          |> URI.to_string()

        put_change(changes, :fed_mail, fed_mail)
    end
  end

  defp fill_host(%URI{host: nil, path: nil} = uri), do: %{uri | host: "example.com"}
  defp fill_host(%URI{host: nil, path: path} = uri), do: %{uri | host: path}
  defp fill_host(uri), do: uri

  defp force_fields(uri) do
    %{uri | scheme: "https", port: 443, path: "/", userinfo: nil, query: nil, fragment: nil}
  end
end
