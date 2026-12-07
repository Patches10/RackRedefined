defmodule RackDesigns.Projects.InstructionStep do
  use Ecto.Schema
  import Ecto.Changeset

  schema "instruction_steps" do
    field :position, :integer, default: 0
    field :title, :string
    field :body, :string
    field :image_path, :string
    belongs_to :project, RackDesigns.Projects.Project
    timestamps(type: :utc_datetime)
  end

  def changeset(s, attrs) do
    s
    |> cast(attrs, [:position, :title, :body, :image_path])
    |> validate_required([:title])
  end
end
