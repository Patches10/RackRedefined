defmodule RackDesignsWeb.ExportController do
  use RackDesignsWeb, :controller
  alias RackDesigns.{Projects, Exports}

  def show(conn, %{"id" => id, "kind" => kind})
      when kind in ["bom", "cable_plan", "port_map", "labels", "harvest"] do
    project = Projects.get_project!(id)
    {filename, type, body} = Exports.export(project, kind)
    send_download(conn, {:binary, body}, filename: filename, content_type: type)
  end

  def show(conn, _), do: conn |> put_status(:not_found) |> text("Unknown export")
end
