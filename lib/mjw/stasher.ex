defmodule Mjw.Stasher do
  @moduledoc """
  I stash frontend opque data and forget them automatically
  """

  use GenServer
  alias Mjw.Defaults
  alias :ets, as: ETS

  # client
  @doc false
  def start_link(default) when is_list(default) do
    GenServer.start_link(__MODULE__, default, name: __MODULE__)
  end

  @doc ~S"""
  put a value in the cache and return its key to retrieve later. return the key to retrieve
  """
  def remember(value) do
    key = :crypto.strong_rand_bytes(Defaults.remember_key_length())
    ETS.insert(__MODULE__, {key, value})
    Process.send_after(__MODULE__, {:forget, key}, Defaults.remember_period() * 1000)
    key
  end

  @doc ~S"""
  remove the value associated with the key from the cache, return :ok
  """
  def forget(key), do: ETS.delete(__MODULE__, key)

  @doc ~S"""
  retrieve the value associated with the key from the cache, or nil
  """
  def retrieve(key) do
    case ETS.lookup(__MODULE__, key) do
      [{^key, value}] -> {:ok, value}
      [] -> {:error, :expired}
    end
  end

  # server

  @impl true
  def init(_) do
    ETS.new(__MODULE__, [:named_table, :public])
    {:ok, nil}
  end

  @impl true
  def handle_info({:forget, key}, state) do
    ETS.delete(__MODULE__, key)
    {:noreply, state}
  end
end
