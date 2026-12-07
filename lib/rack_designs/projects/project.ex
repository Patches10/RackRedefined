defmodule RackDesigns.Projects.Project do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(draft in_review approved released)
  @label_schemes ~w(location sequential)

  schema "projects" do
    field :name, :string
    field :customer, :string
    field :site, :string
    field :deal_number, :string
    field :sales_order, :string
    field :jira_key, :string
    field :status, :string, default: "draft"
    field :revision, :integer, default: 1
    field :due_date, :date
    field :description, :string
    field :cable_label_scheme, :string, default: "sequential"

    has_many :racks, RackDesigns.Projects.Rack, preload_order: [asc: :position, asc: :id]
    has_many :connections, RackDesigns.Projects.Connection
    has_many :bom_items, RackDesigns.Projects.BomItem
    has_many :harvest_fields, RackDesigns.Projects.HarvestField, preload_order: [asc: :position]

    has_many :instruction_steps, RackDesigns.Projects.InstructionStep,
      preload_order: [asc: :position]

    has_many :checklist_items, RackDesigns.Projects.ChecklistItem, preload_order: [asc: :position]
    has_many :version_notes, RackDesigns.Projects.VersionNote, preload_order: [desc: :inserted_at]

    timestamps(type: :utc_datetime)
  end

  def statuses, do: @statuses
  def label_schemes, do: @label_schemes

  def changeset(project, attrs) do
    project
    |> cast(attrs, [
      :name,
      :customer,
      :site,
      :deal_number,
      :sales_order,
      :jira_key,
      :status,
      :due_date,
      :description,
      :cable_label_scheme
    ])
    |> validate_required([:name])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:cable_label_scheme, @label_schemes)
  end
end
