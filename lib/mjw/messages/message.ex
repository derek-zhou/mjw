defmodule Mjw.Messages.Message do
  use Ecto.Schema
  import Ecto.Changeset
  alias Mjw.Accounts.User

  schema "messages" do
    # refer to the user of the other side of the communication, cannot be user 1 (me)
    belongs_to :user, User
    # 0: from me
    # 1: from peer
    field :type, :integer, default: 0
    # 0: draft
    # 1: mailed
    field :status, :integer, default: 0
    field :body, :string, default: ""

    timestamps()
  end

  @doc false
  def changeset(message, attrs) do
    message
    |> cast(attrs, [
      :user_id,
      :type,
      :status,
      :body
    ])
    |> validate_required([:user_id])
  end
end
