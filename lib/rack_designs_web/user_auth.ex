defmodule RackDesignsWeb.UserAuth do
  @moduledoc """
  Lightweight sign-in: people enter their name, which is kept in the session
  and shown to collaborators (presence, checklist sign-offs, version notes).

  This is a placeholder for company SSO (e.g. Okta). Swap `fetch_user/2`
  and the login page for an OIDC flow later; the rest of the app only reads
  `@current_user.name`.
  """
  use RackDesignsWeb, :verified_routes
  import Plug.Conn
  import Phoenix.Controller

  @colors ~w(#2563eb #16a34a #dc2626 #9333ea #ea580c #0891b2 #c026d3 #65a30d #b45309 #4f46e5)

  def user_from_name(nil), do: nil

  def user_from_name(name) do
    %{name: name, color: Enum.at(@colors, :erlang.phash2(name, length(@colors)))}
  end

  def fetch_user(conn, _opts) do
    assign(conn, :current_user, user_from_name(get_session(conn, :user_name)))
  end

  def log_in(conn, name) do
    conn
    |> renew_session()
    |> put_session(:user_name, name)
    |> put_session(:live_socket_id, "users:#{Base.url_encode64(name)}")
  end

  def log_out(conn) do
    if id = get_session(conn, :live_socket_id),
      do: RackDesignsWeb.Endpoint.broadcast(id, "disconnect", %{})

    renew_session(conn)
  end

  defp renew_session(conn) do
    delete_csrf_token()
    conn |> configure_session(renew: true) |> clear_session()
  end

  def on_mount(:require_user, _params, session, socket) do
    case user_from_name(session["user_name"]) do
      nil ->
        {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/login")}

      user ->
        {:cont, Phoenix.Component.assign(socket, :current_user, user)}
    end
  end

  def require_user(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
    else
      conn |> redirect(to: ~p"/login") |> halt()
    end
  end
end
