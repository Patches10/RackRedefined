defmodule RackDesigns.Projects do
  @moduledoc """
  The rack design workspace: projects and everything that used to live in a
  design workbook tab (racks, devices, cabling, BOM, harvest fields, build
  instructions, checklist, version notes).

  Every write broadcasts `{:project_changed, project_id, section, actor}` on
  the project's PubSub topic, which is how everyone looking at the same
  project sees changes live.
  """
  import Ecto.Query
  alias Ecto.Multi
  alias RackDesigns.Repo
  alias RackDesigns.Catalog.Part

  alias RackDesigns.Projects.{
    Project,
    Rack,
    Device,
    Connection,
    BomItem,
    HarvestField,
    InstructionStep,
    ChecklistItem,
    VersionNote,
    Designation
  }

  ## PubSub

  def topic(project_id), do: "project:#{project_id}"

  def subscribe(project_id), do: Phoenix.PubSub.subscribe(RackDesigns.PubSub, topic(project_id))

  def subscribe_all, do: Phoenix.PubSub.subscribe(RackDesigns.PubSub, "projects")

  defp broadcast({:ok, _} = ok, project_id, section, actor) do
    msg = {:project_changed, project_id, section, actor}
    Phoenix.PubSub.broadcast(RackDesigns.PubSub, topic(project_id), msg)
    Phoenix.PubSub.broadcast(RackDesigns.PubSub, "projects", msg)
    RackDesigns.Events.emit(section, project_id, actor)
    ok
  end

  defp broadcast(other, _, _, _), do: other

  ## Projects

  def list_projects do
    counts =
      from(r in Rack, group_by: r.project_id, select: {r.project_id, count(r.id)})
      |> Repo.all()
      |> Map.new()

    from(p in Project, order_by: [desc: p.updated_at])
    |> Repo.all()
    |> Enum.map(&Map.put(&1, :rack_count, Map.get(counts, &1.id, 0)))
  end

  @doc "Loads a project with everything every tab needs."
  def get_project!(id) do
    devices_q = from(d in Device, order_by: [desc_nulls_last: d.position_u, asc: d.id])

    Project
    |> Repo.get!(id)
    |> Repo.preload([
      [racks: [devices: {devices_q, :part}]],
      [connections: from(c in Connection, order_by: [asc: c.designation, asc: c.id])],
      [bom_items: from(b in BomItem, order_by: b.id, preload: :part)],
      :harvest_fields,
      :instruction_steps,
      :checklist_items,
      :version_notes
    ])
  end

  def create_project(attrs, actor \\ nil) do
    Multi.new()
    |> Multi.insert(:project, Project.changeset(%Project{}, attrs))
    |> Multi.run(:defaults, fn repo, %{project: p} -> {:ok, insert_defaults(repo, p)} end)
    |> Repo.transaction()
    |> case do
      {:ok, %{project: p}} -> broadcast({:ok, p}, p.id, :project, actor)
      {:error, :project, cs, _} -> {:error, cs}
    end
  end

  # {field, category}: nil category means every device.
  @default_harvest [
    {"Hostname", nil},
    {"Asset Tag", nil},
    {"Serial Number", nil},
    {"MAC (Mgmt)", "server"},
    {"IPMI / iDRAC Password", "server"}
  ]

  @default_checklist [
    {"Pre-build", "BOM verified against received materials"},
    {"Pre-build", "Rack elevation reviewed with engineering"},
    {"Build", "All devices mounted per elevation"},
    {"Build", "Rails and cable management installed"},
    {"Cabling", "Power cables dressed and labeled"},
    {"Cabling", "Data cables dressed and labeled per cable plan"},
    {"QC", "Port mapping verified end to end"},
    {"QC", "Data harvest complete for every device"},
    {"QC", "Rack QC photos taken (front, rear, left, right)"},
    {"Ship", "Packaging and accessory tote checked"}
  ]

  defp insert_defaults(repo, %Project{id: id}) do
    now = DateTime.utc_now(:second)

    harvest =
      @default_harvest
      |> Enum.with_index()
      |> Enum.map(fn {{name, category}, i} ->
        %{
          project_id: id,
          name: name,
          category: category,
          required: true,
          position: i,
          inserted_at: now,
          updated_at: now
        }
      end)

    checklist =
      @default_checklist
      |> Enum.with_index()
      |> Enum.map(fn {{section, text}, i} ->
        %{
          project_id: id,
          section: section,
          text: text,
          position: i,
          done: false,
          inserted_at: now,
          updated_at: now
        }
      end)

    repo.insert_all(HarvestField, harvest)
    repo.insert_all(ChecklistItem, checklist)
    :ok
  end

  def update_project(%Project{} = p, attrs, actor \\ nil) do
    p |> Project.changeset(attrs) |> Repo.update() |> broadcast(p.id, :project, actor)
  end

  def delete_project(%Project{} = p, actor \\ nil) do
    Repo.delete(p) |> broadcast(p.id, :project, actor)
  end

  def change_project(%Project{} = p, attrs \\ %{}), do: Project.changeset(p, attrs)

  ## Racks

  def create_rack(%Project{id: pid} = project, attrs, actor \\ nil) do
    position = length(project.racks || [])

    %Rack{project_id: pid, position: position}
    |> Rack.changeset(attrs)
    |> Repo.insert()
    |> broadcast(pid, :elevation, actor)
  end

  def update_rack(%Rack{} = rack, attrs, actor \\ nil) do
    rack = Repo.preload(rack, devices: :part)
    cs = Rack.changeset(rack, attrs)

    cs =
      case Ecto.Changeset.get_change(cs, :height_u) do
        nil ->
          cs

        h ->
          if Enum.any?(rack.devices, &(Device.top_u(&1) && Device.top_u(&1) > h)),
            do: Ecto.Changeset.add_error(cs, :height_u, "is smaller than a placed device"),
            else: cs
      end

    cs |> Repo.update() |> broadcast(rack.project_id, :elevation, actor)
  end

  def delete_rack(%Rack{} = rack, actor \\ nil) do
    Repo.delete(rack) |> broadcast(rack.project_id, :elevation, actor)
  end

  def get_rack!(id), do: Repo.get!(Rack, id)

  ## Devices (rack elevation)

  def get_device!(id), do: Device |> Repo.get!(id) |> Repo.preload([:part, :rack])

  @doc """
  Places a part in a rack. `attrs` needs `part_id` and either `position_u`
  or `zero_u_side`. Fails with a changeset error when the U range is
  outside the rack or overlaps another device.
  """
  def place_device(%Rack{} = rack, attrs, actor \\ nil) do
    %Device{rack_id: rack.id}
    |> Device.changeset(attrs)
    |> validate_fit(rack)
    |> Repo.insert()
    |> broadcast(rack.project_id, :elevation, actor)
  end

  def update_device(%Device{} = device, attrs, actor \\ nil) do
    device = Repo.preload(device, [:rack, :part])

    device
    |> Device.changeset(attrs)
    |> validate_fit(device.rack)
    |> Repo.update()
    |> broadcast(device.rack.project_id, :elevation, actor)
  end

  @doc "Moves a device to a new rack and/or U position."
  def move_device(%Device{} = device, rack_id, position_u, actor \\ nil) do
    device = Repo.preload(device, [:rack, :part])
    rack = if device.rack_id == rack_id, do: device.rack, else: get_rack!(rack_id)

    if rack.project_id != device.rack.project_id do
      {:error, :wrong_project}
    else
      device
      |> Ecto.Changeset.change(rack_id: rack.id, position_u: position_u)
      |> validate_fit(rack)
      |> Repo.update()
      |> broadcast(rack.project_id, :elevation, actor)
    end
  end

  def delete_device(%Device{} = device, actor \\ nil) do
    device = Repo.preload(device, :rack)
    Repo.delete(device) |> broadcast(device.rack.project_id, :elevation, actor)
  end

  def set_harvest_value(%Device{} = device, field_name, value, actor \\ nil) do
    device = Repo.preload(device, :rack)
    harvest = Map.put(device.harvest || %{}, field_name, value)

    device
    |> Device.harvest_changeset(harvest)
    |> Repo.update()
    |> broadcast(device.rack.project_id, :harvest, actor)
  end

  defp validate_fit(cs, %Rack{} = rack) do
    part_id = Ecto.Changeset.get_field(cs, :part_id)
    u = Ecto.Changeset.get_field(cs, :position_u)
    side = Ecto.Changeset.get_field(cs, :zero_u_side)
    part = part_id && Repo.get(Part, part_id)
    self_id = cs.data.id

    cond do
      is_nil(part) ->
        Ecto.Changeset.add_error(cs, :part_id, "does not exist")

      part.rack_units == 0 and is_nil(u) and is_nil(side) ->
        Ecto.Changeset.put_change(cs, :zero_u_side, "left")

      part.rack_units == 0 and is_nil(u) ->
        cs

      is_nil(u) ->
        Ecto.Changeset.add_error(cs, :position_u, "is required for a #{part.rack_units}U device")

      true ->
        size = max(part.rack_units, 1)
        top = u + size - 1

        cond do
          u < 1 or top > rack.height_u ->
            Ecto.Changeset.add_error(
              cs,
              :position_u,
              "U#{u}-U#{top} doesn't fit in a #{rack.height_u}U rack"
            )

          clash = overlapping(rack.id, u, top, self_id) ->
            Ecto.Changeset.add_error(
              cs,
              :position_u,
              "U#{u}-U#{top} overlaps #{Device.display_name(clash)} at U#{clash.position_u}"
            )

          true ->
            Ecto.Changeset.put_change(cs, :zero_u_side, nil)
        end
    end
  end

  defp overlapping(rack_id, bottom, top, self_id) do
    from(d in Device,
      join: p in assoc(d, :part),
      where: d.rack_id == ^rack_id and not is_nil(d.position_u),
      where:
        d.position_u <= ^top and
          d.position_u + fragment("GREATEST(?, 1)", p.rack_units) - 1 >= ^bottom,
      preload: [part: p],
      limit: 1
    )
    |> then(fn q -> if self_id, do: where(q, [d], d.id != ^self_id), else: q end)
    |> Repo.one()
  end

  ## Connections (cable plan, port mapping, designations)

  def get_connection!(id), do: Repo.get!(Connection, id)

  def create_connection(%Project{} = project, attrs, actor \\ nil) do
    cs =
      %Connection{project_id: project.id}
      |> Connection.changeset(attrs)
      |> validate_ports(project)

    cs =
      if Ecto.Changeset.get_field(cs, :designation) in [nil, ""] and cs.valid? do
        Ecto.Changeset.put_change(
          cs,
          :designation,
          Designation.next(project, Ecto.Changeset.apply_changes(cs))
        )
      else
        cs
      end

    cs |> Repo.insert() |> broadcast(project.id, :cabling, actor)
  end

  def update_connection(%Project{} = project, %Connection{} = c, attrs, actor \\ nil) do
    c
    |> Connection.changeset(attrs)
    |> validate_ports(project)
    |> Repo.update()
    |> broadcast(project.id, :cabling, actor)
  end

  def delete_connection(%Connection{} = c, actor \\ nil) do
    Repo.delete(c) |> broadcast(c.project_id, :cabling, actor)
  end

  def change_connection(%Connection{} = c, attrs \\ %{}), do: Connection.changeset(c, attrs)

  @doc "Re-applies the project's cable label scheme to every cable."
  def renumber_connections(%Project{} = project, actor \\ nil) do
    names = Designation.all(project)

    Repo.transaction(fn ->
      # Two passes avoid transient duplicates if a uniqueness rule is added later.
      Enum.each(project.connections, fn c ->
        Repo.update_all(from(x in Connection, where: x.id == ^c.id),
          set: [designation: Map.fetch!(names, c.id)]
        )
      end)
    end)
    |> broadcast(project.id, :cabling, actor)
  end

  defp validate_ports(cs, project) do
    devices = project |> all_devices() |> Map.new(&{&1.id, &1})

    Enum.reduce([{:a_device_id, :a_port}, {:b_device_id, :b_port}], cs, fn {dev_key, port_key},
                                                                           cs ->
      dev = Map.get(devices, Ecto.Changeset.get_field(cs, dev_key))
      port = Ecto.Changeset.get_field(cs, port_key)

      cond do
        is_nil(Ecto.Changeset.get_field(cs, dev_key)) ->
          cs

        is_nil(dev) ->
          Ecto.Changeset.add_error(cs, dev_key, "is not in this project")

        port in [nil, ""] ->
          cs

        dev.part.port_spec in [nil, ""] ->
          # Parts without a port list accept free-text port names.
          cs

        port not in Enum.map(RackDesigns.Catalog.PortSpec.ports(dev.part.port_spec), & &1.name) ->
          Ecto.Changeset.add_error(
            cs,
            port_key,
            "#{port} is not a port on #{Device.display_name(dev)}"
          )

        true ->
          check_port_free(cs, dev.id, port, project)
      end
    end)
  end

  defp check_port_free(cs, device_id, port, project) do
    self_id = cs.data.id

    taken =
      Enum.any?(project.connections, fn c ->
        c.id != self_id and
          ((c.a_device_id == device_id and c.a_port == port) or
             (c.b_device_id == device_id and c.b_port == port))
      end)

    if taken, do: Ecto.Changeset.add_error(cs, :a_port, "#{port} is already cabled"), else: cs
  end

  @doc "Every device in the project, with `:part` and `:rack` set."
  def all_devices(%Project{racks: racks}) when is_list(racks) do
    for r <- racks, d <- r.devices, do: %{d | rack: r}
  end

  ## BOM

  def add_bom_item(%Project{id: pid}, attrs, actor \\ nil) do
    %BomItem{project_id: pid}
    |> BomItem.changeset(attrs)
    |> Repo.insert()
    |> broadcast(pid, :bom, actor)
  end

  def update_bom_item(%BomItem{} = i, attrs, actor \\ nil) do
    i |> BomItem.changeset(attrs) |> Repo.update() |> broadcast(i.project_id, :bom, actor)
  end

  def delete_bom_item(%BomItem{} = i, actor \\ nil) do
    Repo.delete(i) |> broadcast(i.project_id, :bom, actor)
  end

  def get_bom_item!(id), do: Repo.get!(BomItem, id)

  ## Harvest fields

  def add_harvest_field(%Project{id: pid} = p, attrs, actor \\ nil) do
    %HarvestField{project_id: pid, position: length(p.harvest_fields)}
    |> HarvestField.changeset(attrs)
    |> Repo.insert()
    |> broadcast(pid, :harvest, actor)
  end

  def update_harvest_field(%HarvestField{} = f, attrs, actor \\ nil) do
    f
    |> HarvestField.changeset(attrs)
    |> Repo.update()
    |> broadcast(f.project_id, :harvest, actor)
  end

  def delete_harvest_field(%HarvestField{} = f, actor \\ nil) do
    Repo.delete(f) |> broadcast(f.project_id, :harvest, actor)
  end

  def get_harvest_field!(id), do: Repo.get!(HarvestField, id)

  ## Instructions

  def add_instruction_step(%Project{id: pid} = p, attrs, actor \\ nil) do
    %InstructionStep{project_id: pid, position: length(p.instruction_steps)}
    |> InstructionStep.changeset(attrs)
    |> Repo.insert()
    |> broadcast(pid, :instructions, actor)
  end

  def update_instruction_step(%InstructionStep{} = s, attrs, actor \\ nil) do
    s
    |> InstructionStep.changeset(attrs)
    |> Repo.update()
    |> broadcast(s.project_id, :instructions, actor)
  end

  def delete_instruction_step(%InstructionStep{} = s, actor \\ nil) do
    Repo.delete(s) |> broadcast(s.project_id, :instructions, actor)
  end

  def get_instruction_step!(id), do: Repo.get!(InstructionStep, id)

  @doc "Moves a step up (-1) or down (+1) and renumbers positions."
  def move_instruction_step(%Project{} = p, step_id, delta, actor \\ nil) do
    reorder(p.instruction_steps, InstructionStep, step_id, delta)
    |> broadcast(p.id, :instructions, actor)
  end

  defp reorder(items, schema, id, delta) do
    idx = Enum.find_index(items, &(&1.id == id))
    new_idx = idx && idx + delta

    if is_nil(idx) or new_idx < 0 or new_idx >= length(items) do
      {:ok, :noop}
    else
      {item, rest} = List.pop_at(items, idx)
      reordered = List.insert_at(rest, new_idx, item)

      Repo.transaction(fn ->
        reordered
        |> Enum.with_index()
        |> Enum.each(fn {i, pos} ->
          Repo.update_all(from(x in schema, where: x.id == ^i.id), set: [position: pos])
        end)
      end)
    end
  end

  ## Checklist

  def add_checklist_item(%Project{id: pid} = p, attrs, actor \\ nil) do
    %ChecklistItem{project_id: pid, position: length(p.checklist_items)}
    |> ChecklistItem.changeset(attrs)
    |> Repo.insert()
    |> broadcast(pid, :checklist, actor)
  end

  def toggle_checklist_item(%ChecklistItem{} = i, actor) do
    changes =
      if i.done,
        do: [done: false, done_by: nil, done_at: nil],
        else: [done: true, done_by: actor, done_at: DateTime.utc_now(:second)]

    i
    |> Ecto.Changeset.change(changes)
    |> Repo.update()
    |> broadcast(i.project_id, :checklist, actor)
  end

  def delete_checklist_item(%ChecklistItem{} = i, actor \\ nil) do
    Repo.delete(i) |> broadcast(i.project_id, :checklist, actor)
  end

  def get_checklist_item!(id), do: Repo.get!(ChecklistItem, id)

  ## Version notes

  @doc """
  Records a version note. With `bump: true` the project's revision goes up
  by one and the note is filed under the new revision.
  """
  def add_version_note(%Project{} = p, attrs, actor, opts \\ []) do
    Multi.new()
    |> Multi.run(:project, fn repo, _ ->
      if opts[:bump] do
        p |> Ecto.Changeset.change(revision: p.revision + 1) |> repo.update()
      else
        {:ok, p}
      end
    end)
    |> Multi.run(:note, fn repo, %{project: proj} ->
      %VersionNote{project_id: p.id, revision: proj.revision, author: actor}
      |> VersionNote.changeset(attrs)
      |> repo.insert()
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{note: note}} -> broadcast({:ok, note}, p.id, :versions, actor)
      {:error, _, cs, _} -> {:error, cs}
    end
  end

  def delete_version_note(%VersionNote{} = n, actor \\ nil) do
    Repo.delete(n) |> broadcast(n.project_id, :versions, actor)
  end

  def get_version_note!(id), do: Repo.get!(VersionNote, id)
end
