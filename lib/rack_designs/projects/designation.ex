defmodule RackDesigns.Projects.Designation do
  @moduledoc """
  Cable designations (the ID printed on both ends of every cable).

  Two schemes, chosen per project:

    * `"sequential"`: a kind prefix and a running number, `D0001` for data,
      `M0001` for management, `P0001` for power.
    * `"location"`: built from the A end, `R1-U40-Eth1/1`, so a tech can find
      the cable's origin from the label alone. Rack names are shortened to
      their last word.
  """
  alias RackDesigns.Projects
  alias RackDesigns.Projects.{Project, Connection}

  @prefix %{"data" => "D", "mgmt" => "M", "power" => "P"}

  @doc "Designation for a new cable, given the project's existing cables."
  def next(%Project{cable_label_scheme: "location"} = p, %Connection{} = c), do: location(p, c)

  def next(%Project{} = p, %Connection{kind: kind}) do
    prefix = Map.get(@prefix, kind, "C")

    n =
      p.connections
      |> Enum.map(& &1.designation)
      |> Enum.flat_map(fn
        ^prefix <> digits ->
          case Integer.parse(digits) do
            {i, ""} -> [i]
            _ -> []
          end

        _ ->
          []
      end)
      |> Enum.max(fn -> 0 end)

    prefix <> String.pad_leading(Integer.to_string(n + 1), 4, "0")
  end

  @doc "Fresh designations for every cable in the project: `%{connection_id => designation}`."
  def all(%Project{cable_label_scheme: "location"} = p) do
    Map.new(p.connections, &{&1.id, location(p, &1)})
  end

  def all(%Project{} = p) do
    p.connections
    |> Enum.sort_by(&sort_key(p, &1))
    |> Enum.group_by(& &1.kind)
    |> Enum.flat_map(fn {kind, conns} ->
      prefix = Map.get(@prefix, kind, "C")

      conns
      |> Enum.with_index(1)
      |> Enum.map(fn {c, i} ->
        {c.id, prefix <> String.pad_leading(Integer.to_string(i), 4, "0")}
      end)
    end)
    |> Map.new()
  end

  defp sort_key(p, c) do
    devices = device_index(p)

    case Map.get(devices, c.a_device_id) do
      nil -> {0, 0, c.a_port, c.id}
      d -> {d.rack.position, -(d.position_u || 0), c.a_port, c.id}
    end
  end

  defp location(p, c) do
    case Map.get(device_index(p), c.a_device_id) do
      nil -> "C#{c.id}"
      d -> "#{short_rack(d.rack.name)}-#{u_part(d)}-#{c.a_port}"
    end
  end

  defp u_part(%{position_u: nil, zero_u_side: side}),
    do: "0U#{String.first(side || "L") |> String.upcase()}"

  defp u_part(%{position_u: u}), do: "U#{String.pad_leading(Integer.to_string(u), 2, "0")}"

  defp short_rack(name) do
    name |> String.split(~r/\s+/, trim: true) |> List.last() |> Kernel.||("R")
  end

  defp device_index(p), do: p |> Projects.all_devices() |> Map.new(&{&1.id, &1})
end
