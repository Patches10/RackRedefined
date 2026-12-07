defmodule RackDesigns.Reports do
  @moduledoc """
  Read-only views derived from a loaded project (see
  `RackDesigns.Projects.get_project!/1`): BOM rollup, rack stats, cable
  counts, port mapping, labels, harvest completeness and design checks.

  Everything here is a pure function of the project struct, so it is easy to
  test and safe to reuse in exports and future integrations.
  """
  alias RackDesigns.Projects
  alias RackDesigns.Projects.{Project, Device, HarvestField}
  alias RackDesigns.Catalog.{Part, PortSpec}

  ## BOM

  @doc """
  BOM lines: one per catalog part (rack-mounted devices plus loose BOM
  items), followed by one line per cable type from the cable plan.
  """
  def bom(%Project{} = p) do
    placed =
      p
      |> Projects.all_devices()
      |> Enum.map(&{&1.part, 1, :placed})

    loose = Enum.map(p.bom_items, &{&1.part, &1.quantity, :loose})

    parts =
      (placed ++ loose)
      |> Enum.group_by(fn {part, _, _} -> part.id end)
      |> Enum.map(fn {_id, [{part, _, _} | _] = rows} ->
        %{
          part_number: part.part_number,
          description: Part.label(part) <> desc_suffix(part),
          category: part.category,
          placed:
            rows |> Enum.filter(&(elem(&1, 2) == :placed)) |> Enum.map(&elem(&1, 1)) |> Enum.sum(),
          loose:
            rows |> Enum.filter(&(elem(&1, 2) == :loose)) |> Enum.map(&elem(&1, 1)) |> Enum.sum(),
          quantity: rows |> Enum.map(&elem(&1, 1)) |> Enum.sum()
        }
      end)
      |> Enum.sort_by(&{category_order(&1.category), &1.part_number})

    cables =
      p
      |> cable_counts()
      |> Enum.map(fn row ->
        %{
          part_number: nil,
          description:
            "Cable: #{row.kind} #{row.media || ""} #{fmt_len(row.length_m)} #{row.color || ""}"
            |> squish(),
          category: "cable",
          placed: 0,
          loose: row.count,
          quantity: row.count
        }
      end)

    parts ++ cables
  end

  defp desc_suffix(%Part{description: d}) when d not in [nil, ""], do: " - " <> d
  defp desc_suffix(_), do: ""

  defp category_order(c), do: Enum.find_index(Part.categories(), &(&1 == c)) || 99

  ## Racks

  @doc "U usage, weight and power for one rack."
  def rack_stats(rack) do
    devices = rack.devices

    used =
      devices
      |> Enum.reject(&is_nil(&1.position_u))
      |> Enum.map(&max(&1.part.rack_units, 1))
      |> Enum.sum()

    weight =
      devices
      |> Enum.map(&(&1.part.weight_kg || Decimal.new(0)))
      |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

    watts = devices |> Enum.map(&(&1.part.power_watts || 0)) |> Enum.sum()

    %{
      used_u: used,
      free_u: rack.height_u - used,
      weight_kg: weight,
      power_watts: watts,
      over_weight:
        rack.max_weight_kg != nil and Decimal.compare(weight, rack.max_weight_kg) == :gt,
      over_power: rack.power_budget_watts != nil and watts > rack.power_budget_watts
    }
  end

  ## Cabling

  @doc "Cable counts grouped by kind, media, length and color."
  def cable_counts(%Project{connections: conns}) do
    conns
    |> Enum.group_by(
      &{&1.kind, &1.media, &1.length_m && Decimal.normalize(&1.length_m), &1.color}
    )
    |> Enum.map(fn {{kind, media, len, color}, cs} ->
      %{kind: kind, media: media, length_m: len, color: color, count: length(cs)}
    end)
    |> Enum.sort_by(
      &{kind_order(&1.kind), &1.media || "", decimal_sort(&1.length_m), &1.color || ""}
    )
  end

  @doc "Totals per kind: `%{\"data\" => 12, \"power\" => 4, ...}`."
  def cable_totals(%Project{connections: conns}) do
    Enum.frequencies_by(conns, & &1.kind)
  end

  defp kind_order("power"), do: 0
  defp kind_order("data"), do: 1
  defp kind_order(_), do: 2
  defp decimal_sort(nil), do: 0.0
  defp decimal_sort(d), do: Decimal.to_float(d)

  @doc """
  Cable plan rows with both ends resolved to device names and locations.
  """
  def cable_plan(%Project{} = p) do
    idx = device_index(p)

    p.connections
    |> Enum.map(fn c ->
      a = Map.get(idx, c.a_device_id)
      b = Map.get(idx, c.b_device_id)

      %{
        connection: c,
        a_name: a && Device.display_name(a),
        a_location: a && location(a),
        b_name: b && Device.display_name(b),
        b_location: b && location(b)
      }
    end)
  end

  @doc """
  Port map: for each device, every port with what it connects to.
  Returns `[%{device: device, ports: [%{name, kind, media, remote, designation}]}]`.
  """
  def port_map(%Project{} = p) do
    idx = device_index(p)

    by_end =
      Enum.flat_map(p.connections, fn c ->
        [
          {{c.a_device_id, c.a_port}, {c.b_device_id, c.b_port, c}},
          {{c.b_device_id, c.b_port}, {c.a_device_id, c.a_port, c}}
        ]
      end)
      |> Map.new()

    p
    |> Projects.all_devices()
    |> Enum.map(fn d ->
      declared = PortSpec.ports(d.part.port_spec)
      declared_names = MapSet.new(declared, & &1.name)

      # Ports used in cabling that the catalog doesn't list (free-text ports).
      extra =
        by_end
        |> Map.keys()
        |> Enum.filter(fn {dev_id, port} ->
          dev_id == d.id and not MapSet.member?(declared_names, port)
        end)
        |> Enum.map(fn {_, port} -> %PortSpec.Port{name: port, kind: "data", media: nil} end)

      ports =
        Enum.map(declared ++ extra, fn port ->
          case Map.get(by_end, {d.id, port.name}) do
            nil ->
              %{
                name: port.name,
                kind: port.kind,
                media: port.media,
                remote: nil,
                designation: nil
              }

            {rid, rport, c} ->
              remote = Map.get(idx, rid)

              %{
                name: port.name,
                kind: port.kind,
                media: port.media,
                remote: remote && "#{Device.display_name(remote)} #{rport}",
                remote_location: remote && location(remote),
                designation: c.designation
              }
          end
        end)

      %{device: d, ports: ports}
    end)
  end

  ## Labels

  @doc """
  Every label to print: one per device (hostname / asset tag / location)
  and two per cable (one for each end). Each label has up to three lines,
  matching Signal's `LINE_1..LINE_3` text-file label variables.
  """
  def labels(%Project{} = p) do
    idx = device_index(p)

    device_labels =
      p
      |> Projects.all_devices()
      |> Enum.map(fn d ->
        %{
          type: "device",
          ref: Device.display_name(d),
          line_1: d.hostname || Device.display_name(d),
          line_2: d.asset_tag || "",
          line_3: location(d)
        }
      end)

    cable_labels =
      Enum.flat_map(p.connections, fn c ->
        a = Map.get(idx, c.a_device_id)
        b = Map.get(idx, c.b_device_id)

        [
          end_label(c, "A", a, c.a_port, b, c.b_port),
          end_label(c, "B", b, c.b_port, a, c.a_port)
        ]
      end)

    device_labels ++ cable_labels
  end

  defp end_label(c, side, here, here_port, there, there_port) do
    %{
      type: "cable_#{c.kind}",
      ref: "#{c.designation} (#{side})",
      line_1: c.designation || "",
      line_2: "FR #{dev_short(here)} #{here_port}",
      line_3: "TO #{dev_short(there)} #{there_port}"
    }
  end

  defp dev_short(nil), do: "?"
  defp dev_short(d), do: Device.display_name(d)

  ## Data harvesting

  @doc """
  Harvest grid: rows per device with the fields that apply to it and the
  values captured so far, plus overall completeness.
  """
  def harvest(%Project{} = p) do
    rows =
      p
      |> Projects.all_devices()
      |> Enum.map(fn d ->
        fields = Enum.filter(p.harvest_fields, &HarvestField.applies_to?(&1, d.part))
        values = d.harvest || %{}
        required = Enum.filter(fields, & &1.required)
        filled = Enum.count(required, &(Map.get(values, &1.name) not in [nil, ""]))
        %{device: d, fields: fields, values: values, required: length(required), filled: filled}
      end)

    required = rows |> Enum.map(& &1.required) |> Enum.sum()
    filled = rows |> Enum.map(& &1.filled) |> Enum.sum()
    %{rows: rows, required: required, filled: filled, percent: percent(filled, required)}
  end

  ## Overview

  @doc "Headline numbers for the overview tab."
  def summary(%Project{} = p) do
    devices = Projects.all_devices(p)
    done = Enum.count(p.checklist_items, & &1.done)
    h = harvest(p)

    %{
      racks: length(p.racks),
      devices: length(devices),
      cables: length(p.connections),
      cable_totals: cable_totals(p),
      bom_lines: length(bom(p)),
      checklist_done: done,
      checklist_total: length(p.checklist_items),
      checklist_percent: percent(done, length(p.checklist_items)),
      harvest_percent: h.percent,
      issues: issues(p)
    }
  end

  @doc "Design checks a reviewer would otherwise catch by eye."
  def issues(%Project{} = p) do
    rack_issues =
      Enum.flat_map(p.racks, fn r ->
        s = rack_stats(r)

        []
        |> add_if(
          s.over_weight,
          {:error,
           "#{r.name} is over its weight limit (#{s.weight_kg} kg > #{r.max_weight_kg} kg)"}
        )
        |> add_if(
          s.over_power,
          {:error,
           "#{r.name} draws #{s.power_watts} W, over its #{r.power_budget_watts} W budget"}
        )
      end)

    devices = Projects.all_devices(p)

    cabled =
      MapSet.new(
        Enum.flat_map(p.connections, &[{&1.a_device_id, &1.a_port}, {&1.b_device_id, &1.b_port}])
      )

    power_issues =
      Enum.flat_map(devices, fn d ->
        unpowered =
          d.part.port_spec
          |> PortSpec.ports()
          |> Enum.filter(&(&1.kind == "power" and d.part.category != "pdu"))
          |> Enum.reject(&MapSet.member?(cabled, {d.id, &1.name}))

        case unpowered do
          [] ->
            []

          ports ->
            [
              {:warning,
               "#{Device.display_name(d)} has unconnected power inlets: #{Enum.map_join(ports, ", ", & &1.name)}"}
            ]
        end
      end)

    hostname_issues =
      devices
      |> Enum.filter(
        &(&1.part.category in ~w(server switch storage) and &1.hostname in [nil, ""])
      )
      |> Enum.map(&{:warning, "#{Device.display_name(&1)} in #{&1.rack.name} has no hostname"})

    dupes =
      devices
      |> Enum.map(& &1.hostname)
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.frequencies()
      |> Enum.filter(fn {_, n} -> n > 1 end)
      |> Enum.map(fn {h, n} -> {:error, "Hostname #{h} is used #{n} times"} end)

    rack_issues ++ dupes ++ power_issues ++ hostname_issues
  end

  defp add_if(list, true, item), do: list ++ [item]
  defp add_if(list, _, _), do: list

  ## Helpers

  def location(%Device{rack: rack} = d) do
    rack_name = if match?(%{name: _}, rack), do: rack.name, else: "?"

    case d.position_u do
      nil -> "#{rack_name} 0U-#{d.zero_u_side}"
      u -> "#{rack_name} U#{u}" <> if(d.face == "rear", do: " (rear)", else: "")
    end
  end

  defp device_index(p), do: p |> Projects.all_devices() |> Map.new(&{&1.id, &1})

  defp percent(_, 0), do: 100
  defp percent(a, b), do: round(a * 100 / b)

  def fmt_len(nil), do: ""
  def fmt_len(d), do: "#{Decimal.normalize(d) |> Decimal.to_string(:normal)} m"

  defp squish(s), do: s |> String.split() |> Enum.join(" ")
end
