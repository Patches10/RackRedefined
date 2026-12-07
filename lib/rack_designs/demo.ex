defmodule RackDesigns.Demo do
  @moduledoc """
  Demo mode, for a shared online copy of the app.

  Turned on by environment variables (set as Fly secrets / fly.toml env):

    * `DEMO_PASSWORD`    - visitors must enter this on the sign-in page.
    * `DEMO_RESET_HOURS` - wipe everything and re-seed the demo project when
      the app starts up and the last reset is older than this many hours.
      The app sleeps when nobody is using it, so in practice the data goes
      back to a clean demo the first time someone opens it after that long.

  Neither is set when you run the app on your own computer, so nothing here
  changes local development.
  """
  require Logger
  import Ecto.Query
  alias RackDesigns.Repo

  @setting "demo_last_reset_at"

  def password, do: Application.get_env(:rack_designs, :demo_password)
  def password_required?, do: password() not in [nil, ""]

  def password_ok?(given) when is_binary(given) do
    expected = password()
    is_binary(expected) and Plug.Crypto.secure_compare(given, expected)
  end

  def password_ok?(_), do: false

  def reset_hours, do: Application.get_env(:rack_designs, :demo_reset_hours)

  @doc "Runs priv/repo/seeds.exs (safe to run more than once)."
  def seed! do
    seeds = Application.app_dir(:rack_designs, "priv/repo/seeds.exs")
    Code.eval_file(seeds)
    :ok
  end

  @doc "Deletes every project, part and uploaded image, then re-seeds."
  def reset! do
    Logger.info("Demo reset: wiping data and re-seeding")

    tables =
      Repo.query!("""
      SELECT tablename FROM pg_tables
      WHERE schemaname = 'public' AND tablename NOT IN ('schema_migrations', 'app_settings')
      """).rows
      |> Enum.map(fn [t] -> ~s("#{t}") end)

    if tables != [] do
      Repo.query!("TRUNCATE #{Enum.join(tables, ", ")} RESTART IDENTITY CASCADE")
    end

    dir = RackDesigns.Storage.dir()
    if File.dir?(dir), do: dir |> File.ls!() |> Enum.each(&File.rm(Path.join(dir, &1)))

    seed!()
    mark_reset()
    Logger.info("Demo reset: done")
    :ok
  end

  def last_reset_at do
    case Repo.one(from s in "app_settings", where: s.key == @setting, select: s.value) do
      nil ->
        nil

      value ->
        case DateTime.from_iso8601(value) do
          {:ok, dt, _} -> dt
          _ -> nil
        end
    end
  end

  defp mark_reset do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    Repo.insert_all(
      "app_settings",
      [%{key: @setting, value: DateTime.to_iso8601(now), inserted_at: now, updated_at: now}],
      on_conflict: {:replace, [:value, :updated_at]},
      conflict_target: :key
    )
  end

  @doc """
  Started in the supervision tree before the web endpoint. Resets the data if
  `DEMO_RESET_HOURS` is set and the last reset is older than that. Returns
  `:ignore` so no process stays running. A failure is logged, never fatal.
  """
  def child_spec(_), do: %{id: __MODULE__, start: {__MODULE__, :start_link, []}}

  def start_link do
    with hours when is_integer(hours) and hours > 0 <- reset_hours() do
      try do
        last = last_reset_at()

        if is_nil(last) or DateTime.diff(DateTime.utc_now(), last, :hour) >= hours do
          reset!()
        end
      rescue
        e -> Logger.error("Demo reset skipped: " <> Exception.message(e))
      end
    end

    :ignore
  end
end
