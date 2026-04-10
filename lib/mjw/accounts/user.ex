defmodule Mjw.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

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
