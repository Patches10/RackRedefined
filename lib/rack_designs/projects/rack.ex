defmodule RackDesigns.Projects.Rack do
  use Ecto.Schema
  import Ecto.Changeset

  schema "racks" do
    field :name, :string
    field :height_u, :integer, default: 42
    field :location, :string
    field :max_weight_kg, :integer
    field :power_budget_watts, :integer
    field :position, :integer, default: 0

    belongs_to :project, RackDesigns.Projects.Project
    has_many :devices, RackDesigns.Projects.Device

    timestamps(type: :utc_datetime)
  end

  def changeset(rack, attrs) do
    rack
    |> cast(attrs, [:name, :height_u, :location, :max_weight_kg, :power_budget_watts, :position])
    |> validate_required([:name, :height_u])
    |> validate_number(:height_u, greater_than: 0, less_than_or_equal_to: 60)
  end
end
