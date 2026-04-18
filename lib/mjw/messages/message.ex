defmodule Mjw.Messages.Message do
  use Ecto.Schema
  import Ecto.Changeset
  alias Mjw.Accounts.User

  schema "messages" do
    # refer to the user of the other side of the communication, cannot be user 1 (me)
    belongs_to :user, User
    # the parent message, could be nil for cold message
    field :refer, :id
    # 0: from me, peer is local, status goes from 0->1->2->3
    # 1: from me, peer is external status goes from 0->1->3
    # 2: from user written here, status goes from 0->1->2->3
    # 3: from user written from their instance, status goes from 1->2->3
    field :type, :integer, default: 0
    # only used for type 2, to help peer instance to figure out threading 
    field :external_id, :string
    # 0: draft
    # 1: unread 
    # 2: read
    # 3: replied 
    field :status, :integer, default: 0
    field :subject, :string
    field :body, :string

    timestamps(updated_at: false)
  end

  @doc false
  def changeset(message, attrs) do
    message
    |> cast(attrs, [
      :user_id,
      :refer,
      :type,
      :status,
      :external_id,
      :subject,
      :body
    ])
    |> validate_required([:user_id, :subject, :body])
  end
end
