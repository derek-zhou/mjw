defmodule Mjw.Repo.Migrations.AddTables do
  use Ecto.Migration

  def change do
    # make user table
    create table("users") do
      add :fed_mail, :string, size: 255
      add :name, :string, size: 255

      timestamps()
    end

    # make session table
    create table("sessions", primary_key: false) do
      add :key, :string, size: 255, primary_key: true
      add :user_id, references("users")

      timestamps(updated_at: false)
    end

    # make message table
    create table("messages") do
      add :user_id, references("users")
      add :refer, :bigint
      add :type, :int, default: 0
      add :status, :int, default: 0
      add :peer_message_id, :string, size: 255
      add :subject, :string, size: 255
      add :body, :text
      timestamps(updated_at: false)
    end
  end
end
