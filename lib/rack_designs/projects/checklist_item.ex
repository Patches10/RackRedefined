defmodule RackDesigns.Projects.ChecklistItem do
  use Ecto.Schema
  import Ecto.Changeset

  schema "checklist_items" do
    field :position, :integer, default: 0
    field :section, :string
    field :text, :string
    field :done, :boolean, default: false
    field :done_by, :string
    field :done_at, :utc_datetime
    belongs_to :project, RackDesigns.Projects.Project
    timestamps(type: :utc_datetime)
  end

  def changeset(i, attrs) do
    i
    |> cast(attrs, [:position, :section, :text])
    |> validate_required([:text])
  end
end
