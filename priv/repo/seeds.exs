# Seeds a starter parts catalog and one demo project.
#
#     mix run priv/repo/seeds.exs
#
# Safe to run more than once: parts are matched by part number and the demo
# project is only created when no project with its name exists.
alias RackDesigns.{Repo, Catalog, Projects}
alias RackDesigns.Catalog.Part
alias RackDesigns.Projects.Project

parts = [
  %{
    part_number: "DELL-R760",
    manufacturer: "Dell",
    model: "PowerEdge R760",
    description: "2U dual-socket server",
    category: "server",
    rack_units: 2,
    weight_kg: "28.6",
    power_watts: 1100,
    port_spec: "NIC1-2:data:SFP28, LOM1-2:data:RJ45, iDRAC:mgmt:RJ45, PSU1-2:power:C14"
  },
  %{
    part_number: "DELL-R660",
    manufacturer: "Dell",
    model: "PowerEdge R660",
    description: "1U dual-socket server",
    category: "server",
    rack_units: 1,
    weight_kg: "21.1",
    power_watts: 800,
    port_spec: "NIC1-2:data:SFP28, iDRAC:mgmt:RJ45, PSU1-2:power:C14"
  },
  %{
    part_number: "DELL-XE9680",
    manufacturer: "Dell",
    model: "PowerEdge XE9680",
    description: "6U 8x GPU server",
    category: "server",
    rack_units: 6,
    weight_kg: "107",
    power_watts: 11000,
    port_spec: "OSFP1-8:data:OSFP, NIC1-2:data:QSFP112, iDRAC:mgmt:RJ45, PSU1-6:power:C20"
  },
  %{
    part_number: "CSCO-N9K-C93180YC-FX3",
    manufacturer: "Cisco",
    model: "Nexus 93180YC-FX3",
    description: "48x 25G + 6x 100G leaf",
    category: "switch",
    rack_units: 1,
    weight_kg: "8.6",
    power_watts: 450,
    port_spec: "Eth1/1-48:data:SFP28, Eth1/49-54:data:QSFP28, mgmt0:mgmt:RJ45, PSU1-2:power:C14"
  },
  %{
    part_number: "CSCO-N9K-C9348GC-FX3",
    manufacturer: "Cisco",
    model: "Nexus 9348GC-FX3",
    description: "48x 1G copper mgmt switch",
    category: "switch",
    rack_units: 1,
    weight_kg: "6.0",
    power_watts: 350,
    port_spec: "Gi1/1-48:data:RJ45, Eth1/49-52:data:SFP28, mgmt0:mgmt:RJ45, PSU1-2:power:C14"
  },
  %{
    part_number: "PURE-X20R4",
    manufacturer: "Pure Storage",
    model: "FlashArray//X20",
    description: "3U all-flash array",
    category: "storage",
    rack_units: 3,
    weight_kg: "44",
    power_watts: 1100,
    port_spec:
      "CT0.ETH0-3:data:SFP28, CT1.ETH0-3:data:SFP28, CT0.MGMT:mgmt:RJ45, CT1.MGMT:mgmt:RJ45, PSU1-2:power:C14"
  },
  %{
    part_number: "RAR-PX3-5902V",
    manufacturer: "Raritan",
    model: "PX3-5902V",
    description: "0U switched PDU, 24x C13 + 6x C19",
    category: "pdu",
    rack_units: 0,
    weight_kg: "9.5",
    power_watts: 0,
    port_spec: "C13-1-24:power:C13, C19-1-6:power:C19, NET:mgmt:RJ45"
  },
  %{
    part_number: "PANDUIT-CP48BLY",
    manufacturer: "Panduit",
    model: "CP48BLY",
    description: "1U 48-port patch panel",
    category: "patch_panel",
    rack_units: 1,
    weight_kg: "1.5",
    power_watts: 0,
    port_spec: "P1-48:data:RJ45"
  },
  %{
    part_number: "APC-AR3300",
    manufacturer: "APC",
    model: "NetShelter SX 42U",
    description: "42U 600x1200 enclosure",
    category: "accessory",
    rack_units: 0,
    weight_kg: "130",
    power_watts: 0
  },
  %{
    part_number: "BLANK-1U",
    manufacturer: "Generic",
    model: "1U Blank Panel",
    description: "Tool-less blanking panel",
    category: "blank",
    rack_units: 1,
    weight_kg: "0.3",
    power_watts: 0
  },
  %{
    part_number: "RAIL-READYRAILS",
    manufacturer: "Dell",
    model: "ReadyRails II",
    description: "Sliding rails",
    category: "accessory",
    rack_units: 0,
    weight_kg: "2.5"
  },
  %{
    part_number: "CBL-C13C14-2M",
    manufacturer: "Generic",
    model: "C13-C14 2m",
    description: "Power cord",
    category: "cable",
    rack_units: 0
  }
]

for attrs <- parts do
  case Repo.get_by(Part, part_number: attrs.part_number) do
    nil -> {:ok, _} = Catalog.create_part(attrs)
    _ -> :ok
  end
end

part = fn pn -> Repo.get_by!(Part, part_number: pn) end

if is_nil(Repo.get_by(Project, name: "Demo - AI Inference Racks")) do
  {:ok, p} =
    Projects.create_project(
      %{
        name: "Demo - AI Inference Racks",
        customer: "Northwind Traders",
        site: "Chicago DC2",
        deal_number: "AHD-000123",
        description: "Two-rack demo design: compute + network/storage.",
        cable_label_scheme: "sequential"
      },
      "Seed"
    )

  p = Projects.get_project!(p.id)

  {:ok, r1} =
    Projects.create_rack(
      p,
      %{
        name: "Rack R01",
        height_u: 42,
        location: "Row A, Pos 1",
        max_weight_kg: 1000,
        power_budget_watts: 17300
      },
      "Seed"
    )

  p = Projects.get_project!(p.id)

  {:ok, r2} =
    Projects.create_rack(
      p,
      %{
        name: "Rack R02",
        height_u: 42,
        location: "Row A, Pos 2",
        max_weight_kg: 1000,
        power_budget_watts: 17300
      },
      "Seed"
    )

  place = fn rack, pn, attrs ->
    {:ok, d} = Projects.place_device(rack, Map.put(attrs, :part_id, part.(pn).id), "Seed")
    d
  end

  leaf = place.(r1, "CSCO-N9K-C93180YC-FX3", %{position_u: 42, hostname: "nw-leaf-01"})
  mgmt = place.(r1, "CSCO-N9K-C9348GC-FX3", %{position_u: 41, hostname: "nw-mgmt-01"})
  _pp = place.(r1, "PANDUIT-CP48BLY", %{position_u: 40})
  gpu1 = place.(r1, "DELL-XE9680", %{position_u: 2, hostname: "nw-gpu-01"})

  srv =
    for {u, n} <- [{20, 1}, {22, 2}, {24, 3}],
        do: place.(r1, "DELL-R760", %{position_u: u, hostname: "nw-cmp-0#{n}"})

  pdu_a = place.(r1, "RAR-PX3-5902V", %{zero_u_side: "left", hostname: "nw-pdu-r01-a"})
  pdu_b = place.(r1, "RAR-PX3-5902V", %{zero_u_side: "right", hostname: "nw-pdu-r01-b"})

  _stor = place.(r2, "PURE-X20R4", %{position_u: 20, hostname: "nw-fa-01"})
  _leaf2 = place.(r2, "CSCO-N9K-C93180YC-FX3", %{position_u: 42, hostname: "nw-leaf-02"})

  conns =
    Enum.with_index(srv, 1)
    |> Enum.flat_map(fn {s, i} ->
      [
        %{
          a_device_id: s.id,
          a_port: "NIC1",
          b_device_id: leaf.id,
          b_port: "Eth1/#{i}",
          kind: "data",
          media: "SFP28 DAC",
          length_m: "3",
          color: "black"
        },
        %{
          a_device_id: s.id,
          a_port: "iDRAC",
          b_device_id: mgmt.id,
          b_port: "Gi1/#{i}",
          kind: "mgmt",
          media: "Cat6",
          length_m: "3",
          color: "blue"
        },
        %{
          a_device_id: s.id,
          a_port: "PSU1",
          b_device_id: pdu_a.id,
          b_port: "C13-#{i}",
          kind: "power",
          media: "C13-C14",
          length_m: "2",
          color: "black"
        },
        %{
          a_device_id: s.id,
          a_port: "PSU2",
          b_device_id: pdu_b.id,
          b_port: "C13-#{i}",
          kind: "power",
          media: "C13-C14",
          length_m: "2",
          color: "grey"
        }
      ]
    end)

  conns =
    conns ++
      [
        %{
          a_device_id: gpu1.id,
          a_port: "iDRAC",
          b_device_id: mgmt.id,
          b_port: "Gi1/10",
          kind: "mgmt",
          media: "Cat6",
          length_m: "3",
          color: "blue"
        },
        %{
          a_device_id: leaf.id,
          a_port: "PSU1",
          b_device_id: pdu_a.id,
          b_port: "C13-20",
          kind: "power",
          media: "C13-C14",
          length_m: "2",
          color: "black"
        },
        %{
          a_device_id: leaf.id,
          a_port: "PSU2",
          b_device_id: pdu_b.id,
          b_port: "C13-20",
          kind: "power",
          media: "C13-C14",
          length_m: "2",
          color: "grey"
        }
      ]

  for c <- conns do
    p = Projects.get_project!(p.id)
    {:ok, _} = Projects.create_connection(p, c, "Seed")
  end

  p = Projects.get_project!(p.id)
  {:ok, _} = Projects.add_bom_item(p, %{part_id: part.("APC-AR3300").id, quantity: 2}, "Seed")

  {:ok, _} =
    Projects.add_bom_item(p, %{part_id: part.("RAIL-READYRAILS").id, quantity: 4}, "Seed")

  for {t, b} <- [
        {"Install rack and PDUs",
         "Level the rack, install both 0U PDUs (A side left, B side right) and confirm input plugs match the site."},
        {"Mount network gear",
         "Mount leaf, management switch and patch panel at the top of rack per the elevation."},
        {"Mount servers",
         "Install rails, then servers from the bottom up. Heaviest gear (XE9680) goes lowest."}
      ] do
    p = Projects.get_project!(p.id)
    {:ok, _} = Projects.add_instruction_step(p, %{title: t, body: b}, "Seed")
  end

  p = Projects.get_project!(p.id)

  {:ok, _} =
    Projects.add_version_note(
      p,
      %{summary: "Initial design", body: "Created from the demo seed."},
      "Seed"
    )
end

IO.puts(
  "Seeded #{Repo.aggregate(Part, :count)} parts and #{Repo.aggregate(Project, :count)} project(s)."
)
