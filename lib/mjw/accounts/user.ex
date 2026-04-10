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
  end
end
