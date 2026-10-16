defmodule Mjw.Repo.Migrations.AddTables do
  use Ecto.Migration

  def change do
    # make user table
    create table("users") do
      timestamps(updated_at: false)
    end

    # make session table
    create table("sessions", primary_key: false) do
      add :key, :binary, primary_key: true
      add :user_id, references("users")

      timestamps(updated_at: false)
    end

    # make message table
    create table("messages") do
      add :user_id, references("users")
      add :type, :int, default: 0
      add :status, :int, default: 0
      add :body, :text
      timestamps()
    end
  end
end
