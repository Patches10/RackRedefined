defmodule RackDesigns.Release do
  @moduledoc """
  Tasks you run against a deployed release, where `mix` isn't available.

      bin/migrate        # run database migrations (Fly runs this on every deploy)
      bin/seed           # add the parts catalog and demo project if missing
      bin/reset_demo     # wipe all data and re-seed the demo project
  """
  @app :rack_designs

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  @doc "Migrates, then seeds. Used as Fly's release command."
  def migrate_and_seed do
    migrate()
    seed()
  end

  def seed do
    start_app()
    RackDesigns.Demo.seed!()
  end

  def reset_demo do
    start_app()
    RackDesigns.Demo.reset!()
  end

  defp start_app do
    load_app()
    # Starts the repo and PubSub without serving web traffic
    # (the web server only starts when PHX_SERVER is set).
    {:ok, _} = Application.ensure_all_started(@app)
  end

  defp repos, do: Application.fetch_env!(@app, :ecto_repos)

  defp load_app do
    # Many platforms require SSL when connecting to the database
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
