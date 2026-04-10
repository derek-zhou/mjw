defmodule Mjw.Messages.Message do
  use Ecto.Schema
  import Ecto.Changeset
  alias Mjw.Accounts.User

  schema "messages" do
    # refer to the user of the other side of the communication, cannot be user 1 (me)
    belongs_to :user, User
    # the parent message, could be nil for cold message
    field :refer, :id
    # 0: from me, 1: from user written here, 2: from user written from their instance
    field :type, :integer, default: 0
    # only used for type 2, to help peer instance to figure out threading 
    field :peer_message_id, :string
    # 0: unread, 1: read, 2: replied, only used for type 1 or 2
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
