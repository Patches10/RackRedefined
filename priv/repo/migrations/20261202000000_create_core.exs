defmodule RackDesigns.Repo.Migrations.CreateCore do
  use Ecto.Migration

  def change do
    create table(:parts) do
      add :part_number, :string, null: false
      add :manufacturer, :string
      add :model, :string
      add :description, :string
      add :category, :string, null: false, default: "other"
      add :rack_units, :integer, null: false, default: 0
      add :weight_kg, :decimal
      add :power_watts, :integer
      add :port_spec, :text
      timestamps(type: :utc_datetime)
    end

    create unique_index(:parts, [:part_number])

    create table(:projects) do
      add :name, :string, null: false
      add :customer, :string
      add :site, :string
      add :deal_number, :string
      add :sales_order, :string
      add :jira_key, :string
      add :status, :string, null: false, default: "draft"
      add :revision, :integer, null: false, default: 1
      add :due_date, :date
      add :description, :text
      add :cable_label_scheme, :string, null: false, default: "sequential"
      timestamps(type: :utc_datetime)
    end

    create table(:racks) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :height_u, :integer, null: false, default: 42
      add :location, :string
      add :max_weight_kg, :integer
      add :power_budget_watts, :integer
      add :position, :integer, null: false, default: 0
      timestamps(type: :utc_datetime)
    end

    create index(:racks, [:project_id])

    create table(:devices) do
      add :rack_id, references(:racks, on_delete: :delete_all), null: false
      add :part_id, references(:parts, on_delete: :restrict), null: false
      add :position_u, :integer
      add :face, :string, null: false, default: "front"
      add :zero_u_side, :string
      add :hostname, :string
      add :asset_tag, :string
      add :harvest, :map, null: false, default: %{}
      add :notes, :string
      timestamps(type: :utc_datetime)
    end

    create index(:devices, [:rack_id])

    create table(:connections) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :a_device_id, references(:devices, on_delete: :delete_all), null: false
      add :a_port, :string, null: false
      add :b_device_id, references(:devices, on_delete: :delete_all), null: false
      add :b_port, :string, null: false
      add :kind, :string, null: false, default: "data"
      add :media, :string
      add :length_m, :decimal
      add :color, :string
      add :designation, :string
      add :notes, :string
      timestamps(type: :utc_datetime)
    end

    create index(:connections, [:project_id])
    create unique_index(:connections, [:a_device_id, :a_port])
    create unique_index(:connections, [:b_device_id, :b_port])

    create table(:bom_items) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :part_id, references(:parts, on_delete: :restrict), null: false
      add :quantity, :integer, null: false, default: 1
      add :notes, :string
      timestamps(type: :utc_datetime)
    end

    create index(:bom_items, [:project_id])

    create table(:harvest_fields) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :category, :string
      add :required, :boolean, null: false, default: true
      add :position, :integer, null: false, default: 0
      timestamps(type: :utc_datetime)
    end

    create index(:harvest_fields, [:project_id])

    create table(:instruction_steps) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :position, :integer, null: false, default: 0
      add :title, :string, null: false
      add :body, :text
      add :image_path, :string
      timestamps(type: :utc_datetime)
    end

    create index(:instruction_steps, [:project_id])

    create table(:checklist_items) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :position, :integer, null: false, default: 0
      add :section, :string
      add :text, :string, null: false
      add :done, :boolean, null: false, default: false
      add :done_by, :string
      add :done_at, :utc_datetime
      timestamps(type: :utc_datetime)
    end

    create index(:checklist_items, [:project_id])

    create table(:version_notes) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :revision, :integer, null: false
      add :author, :string
      add :summary, :string, null: false
      add :body, :text
      timestamps(type: :utc_datetime)
    end

    create index(:version_notes, [:project_id])
  end
end
