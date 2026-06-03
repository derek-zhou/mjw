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

  @behaviour Multiplex.Session
  @ets_sessions Mjw.Accounts.Sessions
  @background_delay 3600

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

    count =
      Enum.reduce(queue, 0, fn token, counter ->
        if has_key?(token, :user) do
          counter
        else
          ETS.delete(@ets_sessions, token)
          counter + 1
        end
      end)

    if count > 0 do
      Logger.info("Accounts: #{count} session key in ets dropped")
    end

    threshold =
      now
      |> NaiveDateTime.add(0 - Defaults.session_ttl())
      |> NaiveDateTime.truncate(:second)

    # cancel all expired sessions
    expired =
      Session
      |> where([l], l.inserted_at < ^threshold)
      |> Repo.all()

    count =
      Enum.reduce(expired, 0, fn session, counter ->
        Repo.delete(session)
        ETS.delete(@ets_sessions, session.key)
        counter + 1
      end)

    if count > 0 do
      Logger.info("Accounts: #{count} expired sessions in db deleted")
    end

    {:noreply, %{state | stack: [], queue: stack}}
  end

  @impl true
  def handle_cast({:enqueue, token}, %__MODULE__{stack: stack} = state) do
    {:noreply, %{state | stack: [token | stack]}}
  end

  @impl true
  def is_worthy?(token) do
    case ETS.member(@ets_sessions, token) do
      true ->
        # add to the queue for future clean up
        GenServer.cast(__MODULE__, {:enqueue, token})
        true

      false ->
        false
    end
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

  defp has_key?(token, key) do
    @ets_sessions
    |> ETS.lookup(token)
    |> Enum.any?(fn item -> elem(item, 1) == key end)
  end

  defp get(token) do
    @ets_sessions
    |> ETS.lookup(token)
    |> Enum.map(fn {_token, key, value} -> {key, value} end)
  end

  defp load(token) do
    session =
      from(t in Session, preload: [:user])
      |> where([t], t.key == ^token)
      |> Repo.one()
      |> db_session()

    Enum.each(session, fn {key, value} ->
      ETS.insert(@ets_sessions, {token, key, value})
    end)

    session
  end

  defp db_session(nil), do: []

  defp db_session(%Session{user: user, inserted_at: ts} = s) do
    now = NaiveDateTime.utc_now()

    # refresh session row if ttl is less than half
    if NaiveDateTime.diff(now, ts) > Defaults.session_ttl() / 2 do
      s
      |> Session.changeset(%{inserted_at: NaiveDateTime.truncate(now, :second)})
      |> Repo.update!()
    end

    [user: user]
  end
end
