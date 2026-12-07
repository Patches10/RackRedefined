defmodule RackDesigns.ReportsTest do
  use RackDesigns.DataCase, async: true
  import RackDesigns.Fixtures
  alias RackDesigns.{Projects, Reports, Exports}

  setup do
    p = project_fixture(%{name: "Report Test"})
    rack = rack_fixture(p, %{max_weight_kg: 30, power_budget_watts: 800})
    part = part_fixture(%{part_number: "SRV-1"})
    a = device_fixture(rack, part, %{position_u: 1, hostname: "srv-a"})
    b = device_fixture(rack, part, %{position_u: 3, hostname: "srv-b"})

    rails =
      part_fixture(%{part_number: "RAILS", category: "accessory", rack_units: 0, port_spec: nil})

    {:ok, _} = Projects.add_bom_item(reload(p), %{part_id: rails.id, quantity: 2}, "T")

    {:ok, _} =
      Projects.create_connection(
        reload(p),
        %{
          a_device_id: a.id,
          a_port: "NIC1",
          b_device_id: b.id,
          b_port: "NIC1",
          kind: "data",
          media: "DAC",
          length_m: "1"
        },
        "T"
      )

    {:ok, _} =
      Projects.create_connection(
        reload(p),
        %{
          a_device_id: a.id,
          a_port: "NIC2",
          b_device_id: b.id,
          b_port: "NIC2",
          kind: "data",
          media: "DAC",
          length_m: "1"
        },
        "T"
      )

    %{project: reload(p), a: a}
  end

  test "BOM rolls up placed devices, loose items and cables", %{project: p} do
    bom = Reports.bom(p)
    assert %{quantity: 2, placed: 2} = Enum.find(bom, &(&1.part_number == "SRV-1"))
    assert %{quantity: 2, loose: 2} = Enum.find(bom, &(&1.part_number == "RAILS"))
    assert %{quantity: 2, category: "cable"} = Enum.find(bom, &(&1.category == "cable"))
  end

  test "cable counts group identical cables", %{project: p} do
    assert [%{kind: "data", media: "DAC", count: 2}] = Reports.cable_counts(p)
  end

  test "rack stats flag weight and power over budget", %{project: p} do
    [rack] = p.racks
    stats = Reports.rack_stats(rack)
    assert stats.used_u == 4
    assert stats.over_weight
    assert stats.over_power
    assert Enum.any?(Reports.issues(p), &match?({:error, "Rack R01 is over its weight" <> _}, &1))
  end

  test "issues flag unconnected power inlets", %{project: p} do
    assert Enum.any?(
             Reports.issues(p),
             &match?({:warning, "srv-a has unconnected power inlets: PSU1, PSU2"}, &1)
           )
  end

  test "port map shows both ends", %{project: p, a: a} do
    %{ports: ports} = Enum.find(Reports.port_map(p), &(&1.device.id == a.id))
    nic1 = Enum.find(ports, &(&1.name == "NIC1"))
    assert nic1.remote == "srv-b NIC1"
    assert nic1.designation == "D0001"
    assert Enum.find(ports, &(&1.name == "BMC")).remote == nil
  end

  test "labels: one per device, two per cable", %{project: p} do
    labels = Reports.labels(p)
    assert Enum.count(labels, &(&1.type == "device")) == 2
    assert Enum.count(labels, &(&1.type == "cable_data")) == 4
    assert Enum.any?(labels, &(&1.line_2 == "FR srv-a NIC1" and &1.line_3 == "TO srv-b NIC1"))
  end

  test "harvest completeness", %{project: p, a: a} do
    before = Reports.harvest(p)
    {:ok, _} = Projects.set_harvest_value(a, "Hostname", "srv-a", "T")
    after_ = Reports.harvest(reload(p))
    assert after_.filled == before.filled + 1
  end

  test "exports produce files", %{project: p} do
    for kind <- Exports.kinds() do
      {name, _type, body} = Exports.export(p, kind)
      assert name =~ "Report_Test_R1_"
      assert byte_size(body) > 10
    end

    {_, _, labels} = Exports.export(p, "labels")
    assert labels =~ "TYPE\tLINE_1\tLINE_2\tLINE_3"
  end

  test "integration payload is plain data", %{project: p} do
    payload = RackDesigns.Integrations.design_payload(p)
    assert [%{name: "Rack R01", devices: [_, _]}] = payload.racks
    assert {:error, :not_configured} = RackDesigns.Integrations.push_design_to_signal(p)
  end
end
