defmodule RackDesigns.DemoTest do
  use RackDesigns.DataCase, async: false
  import ExUnit.CaptureIO
  alias RackDesigns.{Demo, Repo}
  alias RackDesigns.Projects.Project

  test "reset! wipes projects and re-seeds the demo project" do
    capture_io(fn -> Demo.seed!() end)
    {:ok, _} = RackDesigns.Projects.create_project(%{name: "Scratch"}, "Test")
    assert Repo.get_by(Project, name: "Scratch")

    capture_io(fn -> assert :ok = Demo.reset!() end)

    refute Repo.get_by(Project, name: "Scratch")
    assert Repo.get_by(Project, name: "Demo - AI Inference Racks")
    assert %DateTime{} = Demo.last_reset_at()
  end
end
