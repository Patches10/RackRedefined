defmodule RackDesignsWeb.ProjectLiveTest do
  use RackDesignsWeb.ConnCase
  import Phoenix.LiveViewTest
  import RackDesigns.Fixtures
  alias RackDesigns.Projects

  setup %{conn: conn} do
    p = project_fixture(%{name: "Live Test"})
    rack = rack_fixture(p)
    part = part_fixture()
    device_fixture(rack, part, %{position_u: 1, hostname: "srv-a"})

    %{
      conn: init_test_session(conn, %{user_name: "Tester"}),
      project: reload(p),
      rack: rack,
      part: part
    }
  end

  test "redirects to login without a name" do
    assert {:error, {:redirect, %{to: "/login"}}} = live(build_conn(), ~p"/")
  end

  test "login stores the name", %{} do
    conn = post(build_conn(), ~p"/login", %{"user" => %{"name" => "Dana"}})
    assert redirected_to(conn) == "/"
    assert get_session(conn, :user_name) == "Dana"
  end

  test "lists projects", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/")
    assert html =~ "Live Test"
  end

  test "every tab renders", %{conn: conn, project: p} do
    for {tab, label, _, _} <- RackDesignsWeb.ProjectLive.Show.tabs() do
      {:ok, _lv, html} = live(conn, ~p"/projects/#{p}/#{tab}")
      assert html =~ label, "tab #{tab} did not render"
    end
  end

  test "dropping a part places it and others see it live", %{
    conn: conn,
    project: p,
    rack: rack,
    part: part
  } do
    {:ok, lv, _} = live(conn, ~p"/projects/#{p}/elevation")
    other = init_test_session(build_conn(), %{user_name: "Alex"})
    {:ok, lv2, _} = live(other, ~p"/projects/#{p}/elevation")

    lv
    |> element("#rack-dnd")
    |> render_hook("drop", %{"kind" => "part", "id" => part.id, "rack" => rack.id, "u" => 10})

    assert length(Projects.all_devices(reload(p))) == 2
    html = render(lv2)
    assert html =~ "Tester updated the rack elevation"
    assert html =~ "data-drag-device"
  end

  test "overlapping drop shows an error", %{conn: conn, project: p, rack: rack, part: part} do
    {:ok, lv, _} = live(conn, ~p"/projects/#{p}/elevation")

    lv
    |> element("#rack-dnd")
    |> render_hook("drop", %{"kind" => "part", "id" => part.id, "rack" => rack.id, "u" => 2})

    assert render(lv) =~ "overlaps srv-a"
  end

  test "adding a version note bumps the revision", %{conn: conn, project: p} do
    {:ok, lv, _} = live(conn, ~p"/projects/#{p}/versions")

    lv
    |> form("#version-form", note: %{summary: "Second pass", bump: "true"})
    |> render_submit()

    assert render(lv) =~ "Rev R2"
    assert render(lv) =~ "Second pass"
  end

  test "export downloads a CSV", %{conn: conn, project: p} do
    conn = get(conn, ~p"/projects/#{p}/export/bom")
    assert response(conn, 200) =~ "Part Number"
  end
end
