defmodule Mjw.Accounts do
  @moduledoc """
  Accounts management and the callback module for session storage
  """

  alias Mjw.{Repo, Defaults}
  alias Mjw.Accounts.{User, Session}
  import Ecto.Query
  alias :ets, as: ETS
  use GenServer
  require Logger

  @behaviour Cinemux.Session
  @ets_sessions Mjw.Accounts.Sessions
  @background_delay 3600
  @token_length 96

  defstruct stack: [], queue: []

  @doc false
  def start_link(default) when is_list(default) do
    GenServer.start_link(__MODULE__, default, name: __MODULE__)
  end

  @impl true
  def init(_) do
    ETS.new(@ets_sessions, [:duplicate_bag, :named_table, :public])
    Process.send_after(self(), :house_keeping, @background_delay * 1000)
    {:ok, %__MODULE__{}}
  end

  @impl true
  def handle_info(:house_keeping, %__MODULE__{queue: queue, stack: stack} = state) do
    now = NaiveDateTime.utc_now()

    threshold =
      now
      |> NaiveDateTime.add(0 - Defaults.session_ttl())
      |> NaiveDateTime.truncate(:second)

    # cancel all expired sessions
    {count, _} =
      Session
      |> where([l], l.inserted_at < ^threshold)
      |> Repo.delete_all()

    if count > 0 do
      Logger.info("Accounts: #{count} expired sessions in db deleted")
    end

    count =
      Enum.reduce(queue, 0, fn token, counter ->
        case get_value(token, :user) do
          nil ->
            ETS.delete(@ets_sessions, token)
            counter + 1

          old_user ->
            case get_db_session(token) do
              nil ->
                ETS.delete(@ets_sessions, token)
                counter + 1

              %Session{user: new_user} ->
                ETS.delete_object(@ets_sessions, {token, :user, old_user})
                ETS.insert(@ets_sessions, {token, :user, new_user})
                counter
            end
        end
      end)

    if count > 0 do
      Logger.info("Accounts: #{count} session key in ets dropped")
    end

    Process.send_after(self(), :house_keeping, @background_delay * 1000)
    {:noreply, %{state | stack: [], queue: stack}}
  end

  @impl true
  def handle_cast({:enqueue, token}, %__MODULE__{stack: stack} = state) do
    {:noreply, %{state | stack: [token | stack]}}
  end

  @impl true
  def session_cookie_key(), do: "mjw_client_token"

  @impl true
  def new_token() do
    token = :crypto.strong_rand_bytes(@token_length)
    GenServer.cast(__MODULE__, {:enqueue, token})
    token
  end

  @impl true
  def update(_token, []), do: :ok

  @impl true
  def update(token, keywords) do
    case ETS.lookup(@ets_sessions, token) do
      [] ->
        :ok

      sessions ->
        Enum.each(sessions, fn object ->
          if Keyword.has_key?(keywords, elem(object, 1)) do
            ETS.delete_object(@ets_sessions, object)
          end
        end)
    end

    Enum.each(keywords, fn
      {:user, nil} ->
        Repo.delete(%Session{key: token}, stale_error_field: :key)

      {:user, %User{id: user_id} = user} ->
        %Session{}
        |> Session.changeset(%{key: token, user_id: user_id})
        |> Repo.insert(on_conflict: :replace_all, conflict_target: :key)

        ETS.insert(@ets_sessions, {token, :user, user})

      {_key, nil} ->
        :ok

      {key, value} ->
        ETS.insert(@ets_sessions, {token, key, value})
    end)
  end

  @impl true
  def fetch(token) do
    case get(token) do
      [] -> load(token)
      list -> list
    end
  end

  @doc """
  return true if it is the host
  """
  def is_host?(%User{id: 1}), do: true
  def is_host?(_), do: false

  @doc """
  return true if 2 users are the same
  """
  def same_user?(%User{id: user_id}, %User{id: user_id}), do: true
  def same_user?(_, _), do: false

  @doc """
  return all valid conversation ids as a MapSet
  """
  def all_conversation_ids() do
    from(s in Session, select: s.user_id)
    |> Repo.all()
    |> MapSet.new()
  end

  @doc """
  Creates a user.
  """
  def create_user!(), do: Repo.insert!(%User{}, returning: true)

  @doc """
  Update a user.
  """
  def update_user(%User{} = user, attrs) do
    user
    |> User.changeset(attrs)
    |> Repo.update(returning: true)
  end

  @doc """
  Gets a single user.

  Return nil if the User does not exist.
  """
  def get_user(id), do: Repo.get(User, id)

  @doc """
  move all sessions under one user to another user
  """
  def move_sessions(from, to) do
    Session
    |> where([l], l.user_id == ^from)
    |> Repo.all()
    |> Enum.each(fn %Session{key: token} = session ->
      ETS.delete(@ets_sessions, token)

      session
      |> Session.changeset(%{user_id: to})
      |> Repo.update()
    end)
  end

  @doc """
  return all the users that don't have a valid session
  """
  def orphaned_users() do
    query = "select * from users where id not in (select user_id from sessions)"

    case Repo.query(query) do
      {:ok, %{rows: rows, columns: columns}} ->
        Enum.map(rows, &Repo.load(User, {columns, &1}))

      _ ->
        []
    end
  end

  def get_value(token, key) do
    @ets_sessions
    |> ETS.lookup(token)
    |> Enum.any?(fn
      {^token, ^key, value} -> value
      _ -> nil
    end)
  end

  defp get(token) do
    @ets_sessions
    |> ETS.lookup(token)
    |> Enum.map(fn {_token, key, value} -> {key, value} end)
  end

  defp load(token) do
    case get_db_session(token) do
      nil ->
        []

      %Session{user: user} = session ->
        # always refresh the token
        token = new_token()
        ETS.insert(@ets_sessions, {token, :user, user})
        refresh(session, token)
        {token, user: user}
    end
  end

  defp get_db_session(token) do
    from(t in Session, preload: [:user])
    |> where([t], t.key == ^token)
    |> Repo.one()
  end

  defp refresh(%Session{user_id: user_id} = s, token) do
    %Session{}
    |> Session.changeset(%{key: token, user_id: user_id})
    |> Repo.insert()

    # concurrent delete may happen
    Repo.delete(s, allow_stale: true)
  end
end
