defmodule RackDesigns.Fixtures do
  @moduledoc "Test data builders."
  alias RackDesigns.{Catalog, Projects}

  def part_fixture(attrs \\ %{}) do
    {:ok, part} =
      attrs
      |> Enum.into(%{
        part_number: "PN-#{System.unique_integer([:positive])}",
        manufacturer: "Acme",
        model: "Server",
        category: "server",
        rack_units: 2,
        weight_kg: "20",
        power_watts: 500,
        port_spec: "NIC1-2:data:SFP28, BMC:mgmt:RJ45, PSU1-2:power:C14"
      })
      |> Catalog.create_part()

    part
  end

  def project_fixture(attrs \\ %{}) do
    {:ok, p} = Projects.create_project(Enum.into(attrs, %{name: "Test project"}), "Tester")
    Projects.get_project!(p.id)
  end

  def rack_fixture(project, attrs \\ %{}) do
    {:ok, rack} =
      Projects.create_rack(project, Enum.into(attrs, %{name: "Rack R01", height_u: 42}), "Tester")

    rack
  end

  def device_fixture(rack, part, attrs \\ %{}) do
    {:ok, d} =
      Projects.place_device(rack, Enum.into(attrs, %{part_id: part.id, position_u: 1}), "Tester")

    d
  end

  def reload(project), do: Projects.get_project!(project.id)
end
