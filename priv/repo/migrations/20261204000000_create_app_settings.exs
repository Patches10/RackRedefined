defmodule RackDesigns.Repo.Migrations.CreateAppSettings do
  use Ecto.Migration

  # A small key/value table for app-wide state. The demo uses it to remember
  # when its data was last reset ("demo_last_reset_at").
  def change do
    create table(:app_settings, primary_key: false) do
      add :key, :string, primary_key: true
      add :value, :text
      timestamps(type: :utc_datetime)
    end
  end
end
