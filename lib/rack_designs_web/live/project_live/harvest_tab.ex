defmodule RackDesignsWeb.ProjectLive.HarvestTab do
  @moduledoc """
  Data harvesting: the fields techs capture per device (hostname, MAC,
  passwords...) and a grid to fill them in. Each cell saves when you leave
  it, so several people can fill the grid at once.
  """
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.{Projects, Reports}
  alias RackDesigns.Catalog.Part
  alias RackDesigns.Projects.Device

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign(:harvest, Reports.harvest(assigns.project))
     |> assign_new(:show_fields, fn -> false end)}
  end

  @impl true
  def handle_event("toggle_fields", _, socket),
    do: {:noreply, update(socket, :show_fields, &(!&1))}

  def handle_event("set", %{"device" => id, "field" => field, "value" => value}, socket) do
    device = Projects.get_device!(int(id))

    if Map.get(device.harvest || %{}, field) != value do
      {:ok, _} = Projects.set_harvest_value(device, field, value, actor(socket))
    end

    {:noreply, socket}
  end

  def handle_event("add_field", %{"field" => params}, socket) do
    case Projects.add_harvest_field(socket.assigns.project, params, actor(socket)) do
      {:ok, _} -> {:noreply, socket}
      {:error, cs} -> flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("toggle_required", %{"id" => id}, socket) do
    f = Projects.get_harvest_field!(int(id))
    {:ok, _} = Projects.update_harvest_field(f, %{required: !f.required}, actor(socket))
    {:noreply, socket}
  end

  def handle_event("remove_field", %{"id" => id}, socket) do
    {:ok, _} = Projects.delete_harvest_field(Projects.get_harvest_field!(int(id)), actor(socket))
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="space-y-4">
      <div class="flex flex-wrap items-center gap-3">
        <div class="flex items-center gap-2">
          <progress class="progress progress-primary w-40" value={@harvest.percent} max="100"></progress>
          <span class="text-sm">{@harvest.filled}/{@harvest.required} required values ({@harvest.percent}%)</span>
        </div>
        <button class="btn btn-sm" phx-click="toggle_fields" phx-target={@myself}>
          <.icon name="hero-adjustments-horizontal" class="size-4" /> Fields
        </button>
        <.link href={~p"/projects/#{@project}/export/harvest"} class="btn btn-sm ml-auto">
          <.icon name="hero-arrow-down-tray" class="size-4" /> CSV
        </.link>
      </div>

      <div :if={@show_fields} class="card bg-base-200 p-4">
        <h3 class="font-semibold mb-2">Harvest fields</h3>
        <table class="table table-sm mb-3">
          <thead>
            <tr>
              <th>Field</th><th>Applies to</th><th>Required</th><th></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={f <- @project.harvest_fields}>
              <td>{f.name}</td>
              <td>{if f.category in [nil, ""], do: "All devices", else: humanize(f.category)}</td>
              <td>
                <input
                  type="checkbox"
                  class="toggle toggle-sm"
                  checked={f.required}
                  phx-click="toggle_required"
                  phx-value-id={f.id}
                  phx-target={@myself}
                />
              </td>
              <td class="text-right">
                <button
                  class="btn btn-ghost btn-xs"
                  phx-click="remove_field"
                  phx-value-id={f.id}
                  phx-target={@myself}
                  data-confirm="Remove this field? Values already captured stay on the devices."
                >
                  <.icon name="hero-trash" class="size-4" />
                </button>
              </td>
            </tr>
          </tbody>
        </table>
        <form
          id="harvest-field-add"
          phx-submit="add_field"
          phx-target={@myself}
          class="flex flex-wrap gap-2 items-end"
        >
          <input
            name="field[name]"
            placeholder="New field, e.g. BIOS version"
            class="input input-sm"
            required
          />
          <select name="field[category]" class="select select-sm">
            <option value="">All devices</option>
            <option :for={c <- Part.categories()} value={c}>{humanize(c)}</option>
          </select>
          <input type="hidden" name="field[required]" value="true" />
          <button class="btn btn-sm btn-primary">Add field</button>
        </form>
      </div>

      <p :if={@harvest.rows == []} class="opacity-70 text-sm">No devices placed yet.</p>

      <div :if={@harvest.rows != []} class="overflow-x-auto card bg-base-200">
        <table class="table table-xs" id="harvest-grid">
          <thead>
            <tr>
              <th class="sticky left-0 bg-base-200">Device</th>
              <th :for={f <- @project.harvest_fields}>
                {f.name}<span :if={f.required} class="text-error">*</span>
              </th>
            </tr>
          </thead>
          <tbody>
            <tr :for={r <- @harvest.rows} id={"hv-#{r.device.id}"}>
              <td class="sticky left-0 bg-base-200 whitespace-nowrap">
                <div class="font-medium">{Device.display_name(r.device)}</div>
                <div class="opacity-60">{Reports.location(r.device)}</div>
              </td>
              <td :for={f <- @project.harvest_fields}>
                <input
                  :if={f in r.fields}
                  id={"hv-#{r.device.id}-#{f.id}"}
                  value={Map.get(r.values, f.name)}
                  class={[
                    "input input-xs w-36",
                    (f.required and Map.get(r.values, f.name) in [nil, ""]) && "input-warning"
                  ]}
                  phx-blur="set"
                  phx-value-device={r.device.id}
                  phx-value-field={f.name}
                  phx-target={@myself}
                />
                <span :if={f not in r.fields} class="opacity-30">n/a</span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    """
  end
end
