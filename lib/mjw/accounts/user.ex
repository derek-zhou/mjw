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
    |> validate_length(:name, max: 255, count: :bytes)
    |> validate_length(:fed_mail, max: 255, count: :bytes)
    |> validate_format(:fed_mail, ~r/^https:\/\//)
  end
end
