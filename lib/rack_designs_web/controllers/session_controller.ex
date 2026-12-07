defmodule RackDesignsWeb.SessionController do
  use RackDesignsWeb, :controller
  alias RackDesignsWeb.UserAuth
  alias RackDesigns.Demo

  def new(conn, _params) do
    render_form(conn, "")
  end

  def create(conn, %{"user" => user_params}) do
    name = user_params |> Map.get("name", "") |> String.trim()

    cond do
      name == "" ->
        conn |> put_flash(:error, "Please enter your name.") |> render_form("")

      Demo.password_required?() and not Demo.password_ok?(user_params["password"]) ->
        conn |> put_flash(:error, "That demo password isn't right.") |> render_form(name)

      true ->
        conn |> UserAuth.log_in(String.slice(name, 0, 60)) |> redirect(to: ~p"/")
    end
  end

  def delete(conn, _params) do
    conn |> UserAuth.log_out() |> redirect(to: ~p"/login")
  end

  defp render_form(conn, name) do
    render(conn, :new,
      form: Phoenix.Component.to_form(%{"name" => name, "password" => ""}, as: :user),
      password_required: Demo.password_required?()
    )
  end
end
