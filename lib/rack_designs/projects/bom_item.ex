defmodule RackDesigns.Projects.BomItem do
  @moduledoc "A loose BOM line (rails, cables, spares) not placed in a rack."
  use Ecto.Schema
  import Ecto.Changeset

  schema "bom_items" do
    field :quantity, :integer, default: 1
    field :notes, :string
    belongs_to :project, RackDesigns.Projects.Project
    belongs_to :part, RackDesigns.Catalog.Part
    timestamps(type: :utc_datetime)
  end

  def changeset(item, attrs) do
    item
    |> cast(attrs, [:part_id, :quantity, :notes])
    |> validate_required([:part_id, :quantity])
    |> validate_number(:quantity, greater_than: 0)
  end
end
