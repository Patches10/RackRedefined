defmodule RackDesignsWeb.DemoLoginTest do
  use RackDesignsWeb.ConnCase, async: false

  setup do
    Application.put_env(:rack_designs, :demo_password, "racks2026")
    on_exit(fn -> Application.delete_env(:rack_designs, :demo_password) end)
  end

  test "asks for the demo password when one is set", %{conn: conn} do
    assert get(conn, ~p"/login") |> html_response(200) =~ "Demo password"
  end

  test "refuses a wrong demo password", %{conn: conn} do
    conn = post(conn, ~p"/login", %{"user" => %{"name" => "Dana", "password" => "nope"}})
    assert html_response(conn, 200) =~ "demo password"
    refute get_session(conn, :user_name)
  end

  test "signs in with the right demo password", %{conn: conn} do
    conn = post(conn, ~p"/login", %{"user" => %{"name" => "Dana", "password" => "racks2026"}})
    assert redirected_to(conn) == ~p"/"
  end
end
