defmodule RackDesignsWeb.ProjectLive.DesignationsTab do
  @moduledoc "Cable designations: the scheme, the ID on each cable, and both end labels."
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.{Projects, Reports}

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign(:rows, Reports.cable_plan(assigns.project))
     |> assign(:dupes, duplicates(assigns.project))}
  end

  defp duplicates(project) do
    project.connections
    |> Enum.map(& &1.designation)
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.frequencies()
    |> Enum.filter(fn {_, n} -> n > 1 end)
    |> Enum.map(&elem(&1, 0))
    |> MapSet.new()
  end

  @impl true
  def handle_event("scheme", %{"scheme" => scheme}, socket) do
    case Projects.update_project(
           socket.assigns.project,
           %{cable_label_scheme: scheme},
           actor(socket)
         ) do
      {:ok, _} -> {:noreply, socket}
      {:error, cs} -> flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("renumber", _, socket) do
    {:ok, _} = Projects.renumber_connections(socket.assigns.project, actor(socket))
    flash_info("Cable designations regenerated.")
    {:noreply, socket}
  end

  def handle_event("rename", %{"id" => id, "value" => value}, socket) do
    c = Projects.get_connection!(int(id))

    if value != c.designation do
      case Projects.update_connection(
             socket.assigns.project,
             c,
             %{designation: String.trim(value)},
             actor(socket)
           ) do
        {:ok, _} -> {:noreply, socket}
        {:error, cs} -> flash_error(cs) && {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="space-y-6">
      <div class="card bg-base-200 p-5">
        <h2 class="font-semibold mb-2">Designation scheme</h2>
        <div class="flex flex-wrap gap-4 items-center">
          <form id="designation-scheme" phx-change="scheme" phx-target={@myself}>
            <select name="scheme" class="select select-sm">
              <option value="sequential" selected={@project.cable_label_scheme == "sequential"}>
                Sequential (D0001 data, M0001 mgmt, P0001 power)
              </option>
              <option value="location" selected={@project.cable_label_scheme == "location"}>
                Location of A end (R01-U40-Eth1/1)
              </option>
            </select>
          </form>
          <button
            class="btn btn-sm"
            phx-click="renumber"
            phx-target={@myself}
            data-confirm="Replace every cable's designation using this scheme? Labels already printed would no longer match."
          >
            <.icon name="hero-arrow-path" class="size-4" /> Regenerate all
          </button>
        </div>
        <p class="text-xs opacity-70 mt-2">
          New cables get a designation automatically. You can type over any of them below.
        </p>
      </div>

      <div class="card bg-base-200 p-5">
        <h2 class="font-semibold mb-2">Cable designations ({length(@rows)})</h2>
        <p :if={MapSet.size(@dupes) > 0} class="text-error text-sm mb-2">
          Duplicate designations: {Enum.join(@dupes, ", ")}
        </p>
        <div class="overflow-x-auto">
          <table class="table table-sm">
            <thead>
              <tr>
                <th class="w-48">Designation</th><th>Type</th><th>A-end label</th><th>B-end label</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={r <- @rows} id={"desig-#{r.connection.id}"}>
                <td>
                  <input
                    value={r.connection.designation}
                    class={[
                      "input input-xs font-mono w-40",
                      MapSet.member?(@dupes, r.connection.designation) && "input-error"
                    ]}
                    phx-blur="rename"
                    phx-value-id={r.connection.id}
                    phx-target={@myself}
                  />
                </td>
                <td><.kind_badge kind={r.connection.kind} /></td>
                <td class="font-mono text-xs leading-tight">
                  <div class="font-bold">{r.connection.designation}</div>
                  <div>FR {r.a_name} {r.connection.a_port}</div>
                  <div>TO {r.b_name} {r.connection.b_port}</div>
                </td>
                <td class="font-mono text-xs leading-tight">
                  <div class="font-bold">{r.connection.designation}</div>
                  <div>FR {r.b_name} {r.connection.b_port}</div>
                  <div>TO {r.a_name} {r.connection.a_port}</div>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
    """
  end
end
