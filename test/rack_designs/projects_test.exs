defmodule RackDesigns.ProjectsTest do
  use RackDesigns.DataCase, async: true
  import RackDesigns.Fixtures
  alias RackDesigns.Projects

  describe "projects" do
    test "new projects get default harvest fields and checklist" do
      p = project_fixture()
      assert Enum.map(p.harvest_fields, & &1.name) |> Enum.member?("Hostname")
      assert length(p.checklist_items) > 0
      assert p.revision == 1
    end

    test "changes are broadcast to subscribers" do
      p = project_fixture()
      Projects.subscribe(p.id)
      {:ok, _} = Projects.update_project(p, %{site: "DC9"}, "Alex")
      assert_receive {:project_changed, id, :project, "Alex"}
      assert id == p.id
    end
  end

  describe "rack elevation" do
    setup do
      p = project_fixture()
      %{project: p, rack: rack_fixture(p, %{height_u: 10}), part: part_fixture(%{rack_units: 2})}
    end

    test "places a device in free space", %{rack: rack, part: part} do
      assert {:ok, d} = Projects.place_device(rack, %{part_id: part.id, position_u: 3}, "T")
      assert d.position_u == 3
    end

    test "refuses overlapping devices", %{rack: rack, part: part} do
      device_fixture(rack, part, %{position_u: 3, hostname: "a"})
      assert {:error, cs} = Projects.place_device(rack, %{part_id: part.id, position_u: 4}, "T")
      assert %{position_u: [msg]} = errors_on(cs)
      assert msg =~ "overlaps a"
      # Directly above is fine: 2U at U3 covers U3-U4.
      assert {:ok, _} = Projects.place_device(rack, %{part_id: part.id, position_u: 5}, "T")
    end

    test "refuses devices that stick out of the rack", %{rack: rack, part: part} do
      assert {:error, cs} = Projects.place_device(rack, %{part_id: part.id, position_u: 10}, "T")
      assert %{position_u: [msg]} = errors_on(cs)
      assert msg =~ "doesn't fit"
    end

    test "zero-U parts go on a side, not a U", %{rack: rack} do
      pdu = part_fixture(%{rack_units: 0, category: "pdu", port_spec: "C13-1-4:power:C13"})
      assert {:ok, d} = Projects.place_device(rack, %{part_id: pdu.id}, "T")
      assert d.position_u == nil and d.zero_u_side == "left"
    end

    test "moving a device checks for collisions, ignoring itself", %{rack: rack, part: part} do
      a = device_fixture(rack, part, %{position_u: 1})
      _b = device_fixture(rack, part, %{position_u: 5})
      assert {:ok, moved} = Projects.move_device(a, rack.id, 2, "T")
      assert moved.position_u == 2
      assert {:error, _} = Projects.move_device(a, rack.id, 4, "T")
    end

    test "a rack can't shrink below its devices", %{rack: rack, part: part} do
      device_fixture(rack, part, %{position_u: 8})
      assert {:error, cs} = Projects.update_rack(rack, %{height_u: 8}, "T")
      assert %{height_u: [_]} = errors_on(cs)
    end
  end

  describe "cabling" do
    setup do
      p = project_fixture()
      rack = rack_fixture(p)
      part = part_fixture()
      a = device_fixture(rack, part, %{position_u: 1, hostname: "srv-a"})
      b = device_fixture(rack, part, %{position_u: 3, hostname: "srv-b"})
      %{project: reload(p), a: a, b: b}
    end

    test "creates a cable and designates it", %{project: p, a: a, b: b} do
      assert {:ok, c} =
               Projects.create_connection(
                 p,
                 %{
                   a_device_id: a.id,
                   a_port: "NIC1",
                   b_device_id: b.id,
                   b_port: "NIC1",
                   kind: "data"
                 },
                 "T"
               )

      assert c.designation == "D0001"

      p = reload(p)

      {:ok, c2} =
        Projects.create_connection(
          p,
          %{a_device_id: a.id, a_port: "PSU1", b_device_id: b.id, b_port: "PSU1", kind: "power"},
          "T"
        )

      assert c2.designation == "P0001"
    end

    test "rejects ports the part doesn't have", %{project: p, a: a, b: b} do
      assert {:error, cs} =
               Projects.create_connection(
                 p,
                 %{
                   a_device_id: a.id,
                   a_port: "Eth9",
                   b_device_id: b.id,
                   b_port: "NIC1",
                   kind: "data"
                 },
                 "T"
               )

      assert %{a_port: [msg]} = errors_on(cs)
      assert msg =~ "not a port"
    end

    test "rejects a port that's already cabled", %{project: p, a: a, b: b} do
      {:ok, _} =
        Projects.create_connection(
          p,
          %{a_device_id: a.id, a_port: "NIC1", b_device_id: b.id, b_port: "NIC1", kind: "data"},
          "T"
        )

      p = reload(p)

      assert {:error, _} =
               Projects.create_connection(
                 p,
                 %{
                   a_device_id: b.id,
                   a_port: "NIC1",
                   b_device_id: a.id,
                   b_port: "NIC2",
                   kind: "data"
                 },
                 "T"
               )
    end

    test "regenerates designations with the location scheme", %{project: p, a: a, b: b} do
      {:ok, _} =
        Projects.create_connection(
          p,
          %{a_device_id: a.id, a_port: "NIC1", b_device_id: b.id, b_port: "NIC1", kind: "data"},
          "T"
        )

      {:ok, p2} = Projects.update_project(reload(p), %{cable_label_scheme: "location"}, "T")
      {:ok, _} = Projects.renumber_connections(reload(p2), "T")
      assert [%{designation: "R01-U01-NIC1"}] = reload(p).connections
    end

    test "deleting a device removes its cables", %{project: p, a: a, b: b} do
      {:ok, _} =
        Projects.create_connection(
          p,
          %{a_device_id: a.id, a_port: "NIC1", b_device_id: b.id, b_port: "NIC1", kind: "data"},
          "T"
        )

      {:ok, _} = Projects.delete_device(a, "T")
      assert reload(p).connections == []
    end
  end

  describe "workbook sections" do
    test "checklist records who signed off" do
      p = project_fixture()
      [item | _] = p.checklist_items
      {:ok, done} = Projects.toggle_checklist_item(item, "Kevin")
      assert done.done and done.done_by == "Kevin"
      {:ok, undone} = Projects.toggle_checklist_item(done, "Kevin")
      refute undone.done
    end

    test "version notes can bump the revision" do
      p = project_fixture()
      {:ok, n} = Projects.add_version_note(p, %{summary: "Moved storage"}, "Erb", bump: true)
      assert n.revision == 2
      assert reload(p).revision == 2
    end

    test "instruction steps can be reordered" do
      p = project_fixture()

      for t <- ~w(one two three),
          do: {:ok, _} = Projects.add_instruction_step(reload(p), %{title: t}, "T")

      p = reload(p)
      [_, two, _] = p.instruction_steps
      {:ok, _} = Projects.move_instruction_step(p, two.id, -1, "T")
      assert Enum.map(reload(p).instruction_steps, & &1.title) == ~w(two one three)
    end
  end
end
