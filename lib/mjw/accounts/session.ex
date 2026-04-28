defmodule Mjw.Accounts.Session do
  use Ecto.Schema
  import Ecto.Changeset
  alias Mjw.Accounts.User

  @primary_key false

  schema "sessions" do
    field :key, :binary, primary_key: true
    belongs_to :user, User

    timestamps(updated_at: false)
  end

  @doc false
  def changeset(session, attrs) do
    session
    |> cast(attrs, [:key, :user_id])
    |> validate_required([:key, :user_id])
  end
end
