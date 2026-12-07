defmodule RackDesigns.Exports do
  @moduledoc """
  File exports for a loaded project. Each returns `{filename, content_type, body}`.

  * `:bom` / `:cable_plan` / `:port_map` / `:harvest`: CSV
  * `:labels`: tab-separated text in the layout Signal's text-file labels
    expect (`LINE_1`, `LINE_2`, `LINE_3` columns, `<anything>_CableLabels.txt`)
  """
  alias RackDesigns.Reports
  alias RackDesigns.Projects.{Project, Device}

  @kinds ~w(bom cable_plan port_map labels harvest)

  def kinds, do: @kinds

  def export(%Project{} = p, "bom") do
    rows =
      Enum.map(Reports.bom(p), fn r ->
        [r.part_number || "", r.description, r.category, r.placed, r.loose, r.quantity]
      end)

    csv(p, "BOM", ["Part Number", "Description", "Category", "In Racks", "Loose", "Qty"], rows)
  end

  def export(%Project{} = p, "cable_plan") do
    rows =
      Enum.map(Reports.cable_plan(p), fn r ->
        c = r.connection

        [
          c.designation,
          c.kind,
          r.a_name,
          r.a_location,
          c.a_port,
          r.b_name,
          r.b_location,
          c.b_port,
          c.media,
          Reports.fmt_len(c.length_m),
          c.color,
          c.notes
        ]
      end)

    csv(
      p,
      "CablePlan",
      ~w(Designation Type A-Device A-Location A-Port B-Device B-Location B-Port Media Length Color Notes),
      rows
    )
  end

  def export(%Project{} = p, "port_map") do
    rows =
      for %{device: d, ports: ports} <- Reports.port_map(p), port <- ports do
        [
          Device.display_name(d),
          Reports.location(d),
          port.name,
          port.kind,
          port.media,
          port.remote,
          port.designation
        ]
      end

    csv(p, "PortMap", ~w(Device Location Port Kind Media ConnectsTo Designation), rows)
  end

  def export(%Project{} = p, "harvest") do
    fields = Enum.map(p.harvest_fields, & &1.name)

    rows =
      Enum.map(Reports.harvest(p).rows, fn r ->
        [Device.display_name(r.device), Reports.location(r.device)] ++
          Enum.map(fields, &Map.get(r.values, &1, ""))
      end)

    csv(p, "DataHarvest", ["Device", "Location" | fields], rows)
  end

  def export(%Project{} = p, "labels") do
    lines =
      Enum.map(Reports.labels(p), fn l ->
        Enum.join([l.type, l.line_1, l.line_2, l.line_3], "\t")
      end)

    body = Enum.join(["TYPE\tLINE_1\tLINE_2\tLINE_3" | lines], "\r\n") <> "\r\n"
    {filename(p, "CableLabels", "txt"), "text/plain", body}
  end

  defp csv(p, name, header, rows) do
    body =
      [header | rows]
      |> Enum.map(fn row -> row |> Enum.map(&cell/1) |> Enum.join(",") end)
      |> Enum.join("\r\n")

    {filename(p, name, "csv"), "text/csv", body <> "\r\n"}
  end

  defp cell(nil), do: ""

  defp cell(v) do
    s = to_string(v)

    if String.contains?(s, [",", "\"", "\n", "\r"]),
      do: "\"" <> String.replace(s, "\"", "\"\"") <> "\"",
      else: s
  end

  defp filename(p, name, ext) do
    slug = p.name |> String.replace(~r/[^A-Za-z0-9]+/, "_") |> String.trim("_")
    "#{slug}_R#{p.revision}_#{name}.#{ext}"
  end
end
