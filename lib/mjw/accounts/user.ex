defmodule Mjw.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  # please note that the user 1 is hardcoded as me
  schema "users" do
    timestamps(updated_at: false)
  end

  @doc false
  def changeset(user, attrs) do
    cast(user, attrs, [])
  end
end
