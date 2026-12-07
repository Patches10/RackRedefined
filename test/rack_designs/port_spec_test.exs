defmodule RackDesigns.Catalog.PortSpecTest do
  use ExUnit.Case, async: true
  alias RackDesigns.Catalog.PortSpec
  doctest PortSpec, import: true

  test "expands ranges and keeps kind and media" do
    {:ok, ports} = PortSpec.parse("Eth1/1-3:data:SFP28, mgmt0:mgmt:RJ45, PSU1-2:power:C14")
    assert Enum.map(ports, & &1.name) == ~w(Eth1/1 Eth1/2 Eth1/3 mgmt0 PSU1 PSU2)
    assert Enum.find(ports, &(&1.name == "PSU2")).kind == "power"
    assert Enum.find(ports, &(&1.name == "mgmt0")).media == "RJ45"
  end

  test "name only defaults to a data port" do
    assert {:ok, [%{name: "P1", kind: "data", media: nil}]} = PortSpec.parse("P1")
  end

  test "blank and nil specs give no ports" do
    assert {:ok, []} = PortSpec.parse(nil)
    assert {:ok, []} = PortSpec.parse("  ")
  end

  test "rejects unknown kinds and duplicates" do
    assert {:error, msg} = PortSpec.parse("P1:fiber")
    assert msg =~ "must be one of"
    assert {:error, msg} = PortSpec.parse("P1-2, P2")
    assert msg =~ "more than once"
  end
end
