defmodule Mjw.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      MjwWeb.Telemetry,
      Mjw.Repo,
      {DNSCluster, query: Application.get_env(:mjw, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Mjw.PubSub},
      # Start a worker by calling: Mjw.Worker.start_link(arg)
      # {Mjw.Worker, arg},
      # Start the stasher server
      Mjw.Stasher,
      # start the accounts gen_server
      Mjw.Accounts,
      # start the registry for theaters
      {Registry, keys: :unique, name: MjwWeb.Theaters},
      # start the supervisor for theaters
      {DynamicSupervisor, strategy: :one_for_one, name: MjwWeb.TheaterSupervisor},
      # start the theater for bridge permanantly
      {Multiplex.Theater, module: MjwWeb.Bridge, path: "/bridge"},
      # Start to serve requests, typically the last entry
      MjwWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Mjw.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    MjwWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
