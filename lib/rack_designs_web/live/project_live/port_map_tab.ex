defmodule RackDesignsWeb.ProjectLive.PortMapTab do
  @moduledoc "Port mapping: every port of every device and where it goes."
  use RackDesignsWeb, :live_component
  alias RackDesigns.Reports
  alias RackDesigns.Projects.Device

  @impl true
  def update(assigns, socket) do
    map = Reports.port_map(assigns.project)

    {:ok,
     socket
     |> assign(assigns)
     |> assign(:map, map)
     |> assign_new(:device_id, fn -> nil end)
     |> assign_new(:only_connected, fn -> false end)}
  end

  @impl true
  def handle_event("pick", %{"device" => id}, socket) do
    {:noreply, assign(socket, :device_id, if(id == "", do: nil, else: String.to_integer(id)))}
  end

  def handle_event("toggle_connected", _, socket) do
    {:noreply, update(socket, :only_connected, &(!&1))}
  end

  @impl true
  def render(assigns) do
    shown =
      if assigns.device_id,
        do: Enum.filter(assigns.map, &(&1.device.id == assigns.device_id)),
        else: assigns.map

    assigns = assign(assigns, :shown, shown)

    ~H"""
    <div class="space-y-4">
      <div class="flex flex-wrap gap-3 items-center">
        <form id="port-map-pick" phx-change="pick" phx-target={@myself}>
          <select name="device" class="select select-sm">
            <option value="">All devices</option>
            <option :for={%{device: d} <- @map} value={d.id} selected={@device_id == d.id}>
              {Device.display_name(d)} ({Reports.location(d)})
            </option>
          </select>
        </form>
        <label class="label text-sm gap-2">
          <input
            type="checkbox"
            class="checkbox checkbox-sm"
            checked={@only_connected}
            phx-click="toggle_connected"
            phx-target={@myself}
          /> Only cabled ports
        </label>
        <.link href={~p"/projects/#{@project}/export/port_map"} class="btn btn-sm ml-auto">
          <.icon name="hero-arrow-down-tray" class="size-4" /> CSV
        </.link>
      </div>

      <p :if={@map == []} class="opacity-70 text-sm">No devices placed yet.</p>

      <div :for={%{device: d, ports: ports} <- @shown} class="card bg-base-200 p-4" id={"pm-#{d.id}"}>
        <% used = Enum.count(ports, & &1.remote) %>
        <div class="flex justify-between items-baseline mb-2">
          <h3 class="font-semibold">
            {Device.display_name(d)}
            <span class="font-normal text-sm opacity-70">{RackDesigns.Catalog.Part.label(d.part)} · {Reports.location(
              d
            )}</span>
          </h3>
          <span class="text-xs opacity-70">{used} of {length(ports)} ports cabled</span>
        </div>
        <p :if={ports == []} class="text-xs opacity-60">
          This part has no port list. Add one in the parts catalog to map its ports.
        </p>
        <table :if={ports != []} class="table table-xs">
          <thead>
            <tr>
              <th>Port</th><th>Type</th><th>Media</th><th>Connects to</th><th>Location</th><th>
                Cable
              </th>
            </tr>
          </thead>
          <tbody>
            <tr :for={p <- ports} :if={!@only_connected or p.remote} class={!p.remote && "opacity-50"}>
              <td class="font-mono">{p.name}</td>
              <td><.kind_badge kind={p.kind} /></td>
              <td>{p.media}</td>
              <td>{p.remote || "—"}</td>
              <td>{p[:remote_location]}</td>
              <td class="font-mono">{p.designation}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    """
  end
end
