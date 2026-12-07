defmodule RackDesigns.Projects.Connection do
  @moduledoc "One cable: A end (device + port) to B end (device + port)."
  use Ecto.Schema
  import Ecto.Changeset

  @kinds ~w(data mgmt power)

  schema "connections" do
    field :a_port, :string
    field :b_port, :string
    field :kind, :string, default: "data"
    field :media, :string
    field :length_m, :decimal
    field :color, :string
    field :designation, :string
    field :notes, :string

    belongs_to :project, RackDesigns.Projects.Project
    belongs_to :a_device, RackDesigns.Projects.Device
    belongs_to :b_device, RackDesigns.Projects.Device

    timestamps(type: :utc_datetime)
  end

  def kinds, do: @kinds

  def changeset(conn, attrs) do
    conn
    |> cast(attrs, [
      :a_device_id,
      :a_port,
      :b_device_id,
      :b_port,
      :kind,
      :media,
      :length_m,
      :color,
      :designation,
      :notes
    ])
    |> validate_required([:a_device_id, :a_port, :b_device_id, :b_port, :kind])
    |> validate_inclusion(:kind, @kinds)
    |> validate_number(:length_m, greater_than: 0)
    |> validate_not_self()
    |> unique_constraint([:a_device_id, :a_port],
      name: :connections_a_device_id_a_port_index,
      message: "port is already cabled"
    )
    |> unique_constraint([:b_device_id, :b_port],
      name: :connections_b_device_id_b_port_index,
      message: "port is already cabled"
    )
  end

  defp validate_not_self(cs) do
    if get_field(cs, :a_device_id) == get_field(cs, :b_device_id) and
         get_field(cs, :a_port) == get_field(cs, :b_port) and get_field(cs, :a_port) != nil do
      add_error(cs, :b_port, "can't be the same port as the A end")
    else
      cs
    end
  end
end
