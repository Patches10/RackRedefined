defmodule RackDesignsWeb.ProjectLive.CablePlanTab do
  @moduledoc "Cable plan: every cable, end to end. Ports come from each part's port list."
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.{Projects, Reports}
  alias RackDesigns.Catalog.PortSpec
  alias RackDesigns.Projects.{Connection, Device}

  @blank %{"kind" => "data"}

  @impl true
  def update(assigns, socket) do
    socket = assign(socket, assigns)
    devices = Projects.all_devices(assigns.project)

    {:ok,
     socket
     |> assign(:devices, devices)
     |> assign(:rows, Reports.cable_plan(assigns.project))
     |> assign_new(:editing_id, fn -> nil end)
     |> assign_new(:params, fn -> @blank end)
     |> assign_new(:filter, fn -> "" end)
     |> assign_form()}
  end

  defp assign_form(socket, cs \\ nil) do
    cs = cs || Projects.change_connection(%Connection{}, socket.assigns.params)
    assign(socket, :form, to_form(cs, as: :conn))
  end

  @impl true
  def handle_event("change", %{"conn" => params} = all, socket) do
    # When the A port changes, the cable type and media follow that port.
    params =
      if all["_target"] == ["conn", "a_port"],
        do: infer_from_port(params, socket.assigns.devices),
        else: params

    {:noreply, socket |> assign(:params, params) |> assign_form()}
  end

  def handle_event("save", %{"conn" => params}, socket) do
    project = socket.assigns.project

    result =
      case socket.assigns.editing_id do
        nil ->
          Projects.create_connection(project, params, actor(socket))

        id ->
          Projects.update_connection(project, Projects.get_connection!(id), params, actor(socket))
      end

    case result do
      {:ok, _} ->
        # Keep the A device and kind so the next cable from the same device is quick to add.
        keep =
          Map.take(params, ["a_device_id", "b_device_id", "kind", "media", "length_m", "color"])

        {:noreply, socket |> assign(editing_id: nil, params: keep) |> assign_form()}

      {:error, cs} ->
        {:noreply, assign_form(socket, %{cs | action: :insert})}
    end
  end

  def handle_event("edit", %{"id" => id}, socket) do
    c = Projects.get_connection!(int(id))

    params =
      c
      |> Map.take([
        :a_device_id,
        :a_port,
        :b_device_id,
        :b_port,
        :kind,
        :media,
        :length_m,
        :color,
        :designation,
        :notes
      ])
      |> Map.new(fn {k, v} -> {to_string(k), if(is_nil(v), do: "", else: to_string(v))} end)

    {:noreply, socket |> assign(editing_id: c.id, params: params) |> assign_form()}
  end

  def handle_event("cancel", _, socket) do
    {:noreply, socket |> assign(editing_id: nil, params: @blank) |> assign_form()}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    {:ok, _} = Projects.delete_connection(Projects.get_connection!(int(id)), actor(socket))
    {:noreply, socket}
  end

  def handle_event("filter", %{"q" => q}, socket), do: {:noreply, assign(socket, :filter, q)}

  defp infer_from_port(%{"a_device_id" => did, "a_port" => port} = params, devices) do
    with %Device{} = d <- Enum.find(devices, &(to_string(&1.id) == did)),
         %PortSpec.Port{} = p <- Enum.find(PortSpec.ports(d.part.port_spec), &(&1.name == port)) do
      params
      |> Map.put("kind", p.kind)
      |> then(&if(&1["media"] in [nil, ""], do: Map.put(&1, "media", p.media), else: &1))
    else
      _ -> params
    end
  end

  defp infer_from_port(params, _), do: params

  defp port_options(devices, device_id, project, editing_id) do
    case Enum.find(devices, &(to_string(&1.id) == to_string(device_id))) do
      nil ->
        []

      d ->
        used =
          project.connections
          |> Enum.reject(&(&1.id == editing_id))
          |> Enum.flat_map(fn c ->
            [{c.a_device_id, c.a_port}, {c.b_device_id, c.b_port}]
          end)
          |> MapSet.new()

        d.part.port_spec
        |> PortSpec.ports()
        |> Enum.map(fn p ->
          taken = MapSet.member?(used, {d.id, p.name})
          label = "#{p.name} (#{p.kind}#{p.media && ", " <> p.media})#{if taken, do: " - in use"}"
          [key: label, value: p.name, disabled: taken]
        end)
    end
  end

  defp free_text_ports?(devices, device_id) do
    case Enum.find(devices, &(to_string(&1.id) == to_string(device_id))) do
      nil -> false
      d -> d.part.port_spec in [nil, ""]
    end
  end

  defp filtered(rows, ""), do: rows

  defp filtered(rows, q) do
    q = String.downcase(q)

    Enum.filter(rows, fn r ->
      [
        r.connection.designation,
        r.a_name,
        r.b_name,
        r.connection.a_port,
        r.connection.b_port,
        r.connection.media
      ]
      |> Enum.any?(&(&1 && String.contains?(String.downcase(&1), q)))
    end)
  end

  @impl true
  def render(assigns) do
    device_opts =
      Enum.map(assigns.devices, &{"#{Device.display_name(&1)} (#{Reports.location(&1)})", &1.id})

    assigns = assign(assigns, :device_opts, device_opts)

    ~H"""
    <div class="space-y-6">
      <div class="card bg-base-200 p-5">
        <h2 class="font-semibold mb-3">{if @editing_id, do: "Edit cable", else: "Add a cable"}</h2>
        <p :if={@devices == []} class="text-sm opacity-70">
          Place devices on the Rack Elevation tab first.
        </p>
        <.form
          :if={@devices != []}
          for={@form}
          id="cable-form"
          phx-change="change"
          phx-submit="save"
          phx-target={@myself}
          class="grid grid-cols-2 lg:grid-cols-4 gap-x-3"
        >
          <.input
            field={@form[:a_device_id]}
            type="select"
            label="A end device"
            prompt="Choose"
            options={@device_opts}
          />
          <.port_input
            field={@form[:a_port]}
            label="A port"
            options={port_options(@devices, @form[:a_device_id].value, @project, @editing_id)}
            free={free_text_ports?(@devices, @form[:a_device_id].value)}
          />
          <.input
            field={@form[:b_device_id]}
            type="select"
            label="B end device"
            prompt="Choose"
            options={@device_opts}
          />
          <.port_input
            field={@form[:b_port]}
            label="B port"
            options={port_options(@devices, @form[:b_device_id].value, @project, @editing_id)}
            free={free_text_ports?(@devices, @form[:b_device_id].value)}
          />
          <.input
            field={@form[:kind]}
            type="select"
            label="Type"
            options={Enum.map(Connection.kinds(), &{humanize(&1), &1})}
          />
          <.input
            field={@form[:media]}
            label="Media / cable"
            placeholder="Cat6, SFP28 DAC, C13-C14..."
          />
          <.input field={@form[:length_m]} type="number" step="0.1" label="Length (m)" />
          <.input field={@form[:color]} label="Color" placeholder="blue" />
          <.input field={@form[:designation]} label="Designation" placeholder="Auto if blank" />
          <div class="lg:col-span-2"><.input field={@form[:notes]} label="Notes" /></div>
          <div class="flex items-end gap-2 pb-2">
            <button
              :if={@editing_id}
              type="button"
              class="btn btn-sm"
              phx-click="cancel"
              phx-target={@myself}
            >Cancel</button>
            <.button variant="primary" class="btn-sm">{if @editing_id,
              do: "Save cable",
              else: "Add cable"}</.button>
          </div>
        </.form>
      </div>

      <div class="card bg-base-200 p-5">
        <div class="flex flex-wrap justify-between items-center gap-2 mb-2">
          <h2 class="font-semibold">Cables ({length(@rows)})</h2>
          <div class="flex gap-2">
            <form id="cable-filter" phx-change="filter" phx-target={@myself} onsubmit="return false">
              <input
                name="q"
                value={@filter}
                placeholder="Filter"
                class="input input-sm"
                phx-debounce="200"
              />
            </form>
            <.link href={~p"/projects/#{@project}/export/cable_plan"} class="btn btn-sm">
              <.icon name="hero-arrow-down-tray" class="size-4" /> CSV
            </.link>
          </div>
        </div>
        <div class="overflow-x-auto">
          <table class="table table-sm" id="cable-table">
            <thead>
              <tr>
                <th>Designation</th><th>Type</th><th>A end</th><th>A port</th><th></th><th>B end</th><th>
                  B port
                </th>
                <th>Media</th><th>Length</th><th>Color</th><th></th>
              </tr>
            </thead>
            <tbody>
              <tr
                :for={r <- filtered(@rows, @filter)}
                id={"cable-#{r.connection.id}"}
                class={@editing_id == r.connection.id && "bg-warning/10"}
              >
                <td class="font-mono text-xs">{r.connection.designation}</td>
                <td><.kind_badge kind={r.connection.kind} /></td>
                <td>
                  {r.a_name}
                  <div class="text-xs opacity-60">{r.a_location}</div>
                </td>
                <td class="font-mono text-xs">{r.connection.a_port}</td>
                <td><.icon name="hero-arrow-long-right" class="size-4 opacity-50" /></td>
                <td>
                  {r.b_name}
                  <div class="text-xs opacity-60">{r.b_location}</div>
                </td>
                <td class="font-mono text-xs">{r.connection.b_port}</td>
                <td>{r.connection.media}</td>
                <td>{Reports.fmt_len(r.connection.length_m)}</td>
                <td>
                  <span :if={r.connection.color} class="inline-flex items-center gap-1">
                    <span
                      class="size-3 rounded-full border border-base-content/20"
                      style={"background:#{swatch(r.connection.color)}"}
                    />
                    {r.connection.color}
                  </span>
                </td>
                <td class="whitespace-nowrap text-right">
                  <button
                    class="btn btn-ghost btn-xs"
                    phx-click="edit"
                    phx-value-id={r.connection.id}
                    phx-target={@myself}
                  >
                    <.icon name="hero-pencil" class="size-4" />
                  </button>
                  <button
                    class="btn btn-ghost btn-xs"
                    phx-click="delete"
                    phx-value-id={r.connection.id}
                    phx-target={@myself}
                    data-confirm="Delete this cable?"
                  >
                    <.icon name="hero-trash" class="size-4" />
                  </button>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
    """
  end

  attr :field, :any
  attr :label, :string
  attr :options, :list
  attr :free, :boolean

  defp port_input(%{free: true} = assigns) do
    ~H"""
    <.input field={@field} label={@label} placeholder="Port name" />
    """
  end

  defp port_input(assigns) do
    ~H"""
    <.input field={@field} type="select" label={@label} prompt="Choose" options={@options} />
    """
  end
end
