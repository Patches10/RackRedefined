defmodule RackDesigns.Projects.Device do
  @moduledoc """
  A part placed in a rack. `position_u` is the lowest U the device occupies
  (U1 is the bottom of the rack). Zero-U devices (vertical PDUs) have no
  `position_u` and use `zero_u_side` instead.
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "devices" do
    field :position_u, :integer
    field :face, :string, default: "front"
    field :zero_u_side, :string
    field :hostname, :string
    field :asset_tag, :string
    field :harvest, :map, default: %{}
    field :notes, :string

    belongs_to :rack, RackDesigns.Projects.Rack
    belongs_to :part, RackDesigns.Catalog.Part

    timestamps(type: :utc_datetime)
  end

  def changeset(device, attrs) do
    device
    |> cast(attrs, [:part_id, :position_u, :face, :zero_u_side, :hostname, :asset_tag, :notes])
    |> validate_required([:part_id])
    |> validate_inclusion(:face, ~w(front rear))
    |> validate_inclusion(:zero_u_side, ~w(left right))
  end

  def harvest_changeset(device, harvest) do
    change(device, harvest: harvest)
  end

  @doc "Top U the device occupies, or nil for zero-U devices."
  def top_u(%__MODULE__{position_u: nil}), do: nil
  def top_u(%__MODULE__{position_u: u, part: %{rack_units: ru}}), do: u + max(ru, 1) - 1

  @doc "A short name for the device used in lists and labels."
  def display_name(%__MODULE__{hostname: h}) when h not in [nil, ""], do: h

  def display_name(%__MODULE__{} = d) do
    model =
      if match?(%{model: m} when m not in [nil, ""], d.part), do: d.part.model, else: "Device"

    case d.position_u do
      nil -> "#{model} (0U #{d.zero_u_side || ""})" |> String.trim()
      u -> "#{model} U#{u}"
    end
  end
end
