defmodule RackDesigns.Projects.HarvestField do
  @moduledoc """
  A value technicians collect per device at build time (Asset Tag, MAC,
  IPMI password, ...). `category` limits it to one part category; blank
  means every device.
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "harvest_fields" do
    field :name, :string
    field :category, :string
    field :required, :boolean, default: true
    field :position, :integer, default: 0
    belongs_to :project, RackDesigns.Projects.Project
    timestamps(type: :utc_datetime)
  end

  def changeset(f, attrs) do
    f
    |> cast(attrs, [:name, :category, :required, :position])
    |> validate_required([:name])
  end

  def applies_to?(%__MODULE__{category: c}, _part) when c in [nil, ""], do: true
  def applies_to?(%__MODULE__{category: c}, %{category: c}), do: true
  def applies_to?(_, _), do: false
end
