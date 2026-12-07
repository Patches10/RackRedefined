defmodule RackDesigns.Catalog.Part do
  @moduledoc """
  A catalog part: anything that can go in a rack or on a BOM.

  `port_spec` is a short, human-friendly description of the part's ports,
  e.g. `"Eth1/1-48:data:SFP28, mgmt0:mgmt:RJ45, PSU1-2:power:C14"`.
  See `RackDesigns.Catalog.PortSpec`.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @categories ~w(server switch storage pdu patch_panel kvm shelf blank cable accessory other)

  schema "parts" do
    field :part_number, :string
    field :manufacturer, :string
    field :model, :string
    field :description, :string
    field :category, :string, default: "other"
    field :rack_units, :integer, default: 0
    field :weight_kg, :decimal
    field :power_watts, :integer
    field :port_spec, :string

    timestamps(type: :utc_datetime)
  end

  def categories, do: @categories

  def changeset(part, attrs) do
    part
    |> cast(attrs, [
      :part_number,
      :manufacturer,
      :model,
      :description,
      :category,
      :rack_units,
      :weight_kg,
      :power_watts,
      :port_spec
    ])
    |> validate_required([:part_number, :category, :rack_units])
    |> validate_inclusion(:category, @categories)
    |> validate_number(:rack_units, greater_than_or_equal_to: 0, less_than_or_equal_to: 60)
    |> validate_port_spec()
    |> unique_constraint(:part_number)
  end

  defp validate_port_spec(changeset) do
    validate_change(changeset, :port_spec, fn :port_spec, spec ->
      case RackDesigns.Catalog.PortSpec.parse(spec) do
        {:ok, _} -> []
        {:error, msg} -> [port_spec: msg]
      end
    end)
  end

  def label(%__MODULE__{} = p) do
    [p.manufacturer, p.model]
    |> Enum.reject(&blank?/1)
    |> Enum.join(" ")
    |> fallback(p.part_number)
  end

  defp blank?(v), do: v in [nil, ""]
  defp fallback("", pn), do: pn
  defp fallback(s, _), do: s
end
