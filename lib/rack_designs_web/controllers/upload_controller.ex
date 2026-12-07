defmodule RackDesignsWeb.UploadController do
  use RackDesignsWeb, :controller

  def show(conn, %{"name" => name}) do
    path = RackDesigns.Storage.path(name)

    if path && File.exists?(path) do
      conn |> put_resp_header("cache-control", "private, max-age=86400") |> send_file(200, path)
    else
      conn |> put_status(:not_found) |> text("Not found")
    end
  end
end
