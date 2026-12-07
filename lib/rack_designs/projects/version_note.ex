defmodule RackDesigns.Projects.VersionNote do
  use Ecto.Schema
  import Ecto.Changeset

  schema "version_notes" do
    field :revision, :integer
    field :author, :string
    field :summary, :string
    field :body, :string
    belongs_to :project, RackDesigns.Projects.Project
    timestamps(type: :utc_datetime)
  end

  def changeset(n, attrs) do
    n
    |> cast(attrs, [:summary, :body])
    |> validate_required([:summary])
  end
end
