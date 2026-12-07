defmodule RackDesigns.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      RackDesignsWeb.Telemetry,
      RackDesigns.Repo,
      {DNSCluster, query: Application.get_env(:rack_designs, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: RackDesigns.PubSub},
      RackDesignsWeb.Presence,
      # Demo mode only: re-seed stale demo data before taking traffic
      RackDesigns.Demo,
      # Start a worker by calling: RackDesigns.Worker.start_link(arg)
      # {RackDesigns.Worker, arg},
      # Start to serve requests, typically the last entry
      RackDesignsWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: RackDesigns.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    RackDesignsWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
