defmodule RackDesignsWeb.ProjectLive.ElevationTab do
  @moduledoc """
  Rack elevation editor. Drag parts from the catalog onto a U slot, drag
  placed devices to move them (between racks too), or click a part and then
  a slot. Drag and drop is handled by the `RackDnD` hook in `assets/js/app.js`.
  """
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.{Projects, Catalog, Reports}
  alias RackDesigns.Projects.{Device, Rack}

  @row_px 20

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:view, fn -> "front" end)
      |> assign_new(:search, fn -> "" end)
      |> assign_new(:armed_part_id, fn -> nil end)
      |> assign_new(:selected_id, fn -> nil end)
      |> assign_new(:editing_rack_id, fn -> nil end)
      |> assign_new(:rack_form, fn -> nil end)
      |> assign(:row_px, @row_px)

    {:ok, socket |> load_parts() |> assign_selection()}
  end

  defp load_parts(socket) do
    assign(socket, :parts, Catalog.list_parts(search: socket.assigns.search, rackable: true))
  end

  defp assign_selection(socket) do
    devices = Projects.all_devices(socket.assigns.project)
    selected = Enum.find(devices, &(&1.id == socket.assigns.selected_id))

    socket
    |> assign(:selected, selected)
    |> assign(:device_form, selected && to_form(Device.changeset(selected, %{}), as: :device))
  end

  ## Events

  @impl true
  def handle_event("search", %{"q" => q}, socket) do
    {:noreply, socket |> assign(:search, q) |> load_parts()}
  end

  def handle_event("view", %{"view" => v}, socket) when v in ["front", "rear"] do
    {:noreply, assign(socket, :view, v)}
  end

  def handle_event("arm_part", %{"id" => id}, socket) do
    id = int(id)
    armed = if socket.assigns.armed_part_id == id, do: nil, else: id
    {:noreply, assign(socket, :armed_part_id, armed)}
  end

  def handle_event("slot_click", %{"rack" => rack_id, "u" => u}, socket) do
    case socket.assigns.armed_part_id do
      nil -> {:noreply, socket}
      part_id -> {:noreply, place(socket, int(rack_id), part_id, int(u))}
    end
  end

  # From the RackDnD hook. `u` is the bottom U the item should occupy.
  def handle_event("drop", %{"kind" => "part", "id" => id, "rack" => rack_id, "u" => u}, socket) do
    {:noreply, place(socket, int(rack_id), int(id), int(u))}
  end

  def handle_event("drop", %{"kind" => "device", "id" => id, "rack" => rack_id, "u" => u}, socket) do
    device = Projects.get_device!(int(id))

    socket =
      if device.part.rack_units == 0 do
        socket
      else
        case Projects.move_device(device, int(rack_id), int(u), actor(socket)) do
          {:ok, d} -> assign(socket, :selected_id, d.id)
          {:error, %Ecto.Changeset{} = cs} -> flash_error(cs) && socket
          {:error, other} -> flash_error(inspect(other)) && socket
        end
      end

    {:noreply, socket}
  end

  def handle_event("select", %{"id" => id}, socket) do
    {:noreply, socket |> assign(:selected_id, int(id)) |> assign_selection()}
  end

  def handle_event("deselect", _, socket) do
    {:noreply, socket |> assign(:selected_id, nil) |> assign_selection()}
  end

  def handle_event("save_device", %{"device" => params}, socket) do
    device = socket.assigns.selected

    case Projects.update_device(device, params, actor(socket)) do
      {:ok, _} -> {:noreply, socket}
      {:error, cs} -> {:noreply, assign(socket, :device_form, to_form(cs, as: :device))}
    end
  end

  def handle_event("delete_device", _, socket) do
    {:ok, _} = Projects.delete_device(socket.assigns.selected, actor(socket))
    {:noreply, socket |> assign(:selected_id, nil) |> assign(:selected, nil)}
  end

  def handle_event("new_rack", _, socket) do
    n = length(socket.assigns.project.racks) + 1
    name = "Rack R" <> String.pad_leading(Integer.to_string(n), 2, "0")
    form = to_form(Rack.changeset(%Rack{}, %{name: name, height_u: 42}), as: :rack)
    {:noreply, assign(socket, rack_form: form, editing_rack_id: :new)}
  end

  def handle_event("edit_rack", %{"id" => id}, socket) do
    rack = Enum.find(socket.assigns.project.racks, &(&1.id == int(id)))

    {:noreply,
     assign(socket,
       rack_form: to_form(Rack.changeset(rack, %{}), as: :rack),
       editing_rack_id: rack.id
     )}
  end

  def handle_event("cancel_rack", _, socket),
    do: {:noreply, assign(socket, rack_form: nil, editing_rack_id: nil)}

  def handle_event("save_rack", %{"rack" => params}, socket) do
    result =
      case socket.assigns.editing_rack_id do
        :new ->
          Projects.create_rack(socket.assigns.project, params, actor(socket))

        id ->
          rack = Enum.find(socket.assigns.project.racks, &(&1.id == id))
          Projects.update_rack(rack, params, actor(socket))
      end

    case result do
      {:ok, _} -> {:noreply, assign(socket, rack_form: nil, editing_rack_id: nil)}
      {:error, cs} -> {:noreply, assign(socket, :rack_form, to_form(cs, as: :rack))}
    end
  end

  def handle_event("delete_rack", %{"id" => id}, socket) do
    rack = Enum.find(socket.assigns.project.racks, &(&1.id == int(id)))
    {:ok, _} = Projects.delete_rack(rack, actor(socket))
    {:noreply, assign(socket, rack_form: nil, editing_rack_id: nil)}
  end

  defp place(socket, rack_id, part_id, u) do
    rack = Enum.find(socket.assigns.project.racks, &(&1.id == rack_id))
    part = Catalog.get_part!(part_id)

    attrs =
      if part.rack_units == 0,
        do: %{part_id: part_id, zero_u_side: free_side(rack)},
        else: %{part_id: part_id, position_u: u, face: socket.assigns.view}

    case rack && Projects.place_device(rack, attrs, actor(socket)) do
      {:ok, d} -> assign(socket, selected_id: d.id)
      {:error, cs} -> flash_error(cs) && socket
      nil -> socket
    end
  end

  defp free_side(rack) do
    sides = rack.devices |> Enum.map(& &1.zero_u_side) |> Enum.frequencies()
    if Map.get(sides, "left", 0) <= Map.get(sides, "right", 0), do: "left", else: "right"
  end

  ## Rendering

  @impl true
  def render(assigns) do
    ~H"""
    <div class="flex gap-4 items-start">
      <aside class="w-64 shrink-0 card bg-base-200 p-3 sticky top-2">
        <h3 class="font-semibold text-sm mb-2">Parts</h3>
        <form id="part-search" phx-change="search" phx-target={@myself} onsubmit="return false">
          <input
            name="q"
            value={@search}
            placeholder="Search model, PN..."
            class="input input-sm w-full mb-2"
            phx-debounce="200"
            autocomplete="off"
          />
        </form>
        <p class="text-xs opacity-60 mb-2">
          Drag onto a rack, or click a part and then a U slot.
        </p>
        <ul class="space-y-1 max-h-[60vh] overflow-y-auto pr-1" id="part-palette">
          <li
            :for={p <- @parts}
            draggable="true"
            data-drag-part={p.id}
            data-ru={p.rack_units}
            phx-click="arm_part"
            phx-value-id={p.id}
            phx-target={@myself}
            class={[
              "rounded px-2 py-1 text-xs cursor-grab border border-base-300 bg-base-100 hover:border-primary",
              @armed_part_id == p.id && "ring-2 ring-primary"
            ]}
          >
            <div class="font-medium truncate">{RackDesigns.Catalog.Part.label(p)}</div>
            <div class="opacity-60 flex justify-between">
              <span>{humanize(p.category)}</span>
              <span>{if p.rack_units == 0, do: "0U", else: "#{p.rack_units}U"}</span>
            </div>
          </li>
        </ul>
        <.link navigate={~p"/catalog/new"} class="btn btn-ghost btn-xs mt-2">
          <.icon name="hero-plus" class="size-3" /> Add part to catalog
        </.link>
      </aside>

      <div class="flex-1 min-w-0">
        <div class="flex items-center gap-2 mb-3">
          <div class="join">
            <button
              :for={v <- ["front", "rear"]}
              class={["btn btn-sm join-item", @view == v && "btn-active btn-primary"]}
              phx-click="view"
              phx-value-view={v}
              phx-target={@myself}
            >
              {String.capitalize(v)}
            </button>
          </div>
          <button class="btn btn-sm" phx-click="new_rack" phx-target={@myself}>
            <.icon name="hero-plus" class="size-4" /> Add rack
          </button>
          <span :if={@armed_part_id} class="text-xs text-primary">
            Click an empty U to place the selected part. Click the part again to cancel.
          </span>
        </div>

        <.rack_form :if={@rack_form} form={@rack_form} myself={@myself} editing={@editing_rack_id} />

        <p :if={@project.racks == []} class="opacity-70 text-sm py-10 text-center">
          No racks yet. Click <b>Add rack</b> to start the elevation.
        </p>

        <div
          id="rack-dnd"
          phx-hook="RackDnD"
          phx-target={@myself}
          data-target={@myself}
          data-row-px={@row_px}
          class="flex gap-6 overflow-x-auto pb-4"
        >
          <.rack
            :for={rack <- @project.racks}
            rack={rack}
            view={@view}
            row_px={@row_px}
            selected_id={@selected_id}
            myself={@myself}
            stats={Reports.rack_stats(rack)}
          />
        </div>
      </div>

      <aside :if={@selected} class="w-72 shrink-0 card bg-base-200 p-4 sticky top-2">
        <div class="flex justify-between items-start mb-2">
          <div>
            <div class="font-semibold">{Device.display_name(@selected)}</div>
            <div class="text-xs opacity-70">
              {RackDesigns.Catalog.Part.label(@selected.part)} · {@selected.part.part_number}
            </div>
            <div class="text-xs opacity-70">{Reports.location(@selected)}</div>
          </div>
          <button class="btn btn-ghost btn-xs" phx-click="deselect" phx-target={@myself}>
            <.icon name="hero-x-mark" class="size-4" />
          </button>
        </div>
        <.form
          for={@device_form}
          id="device-form"
          phx-submit="save_device"
          phx-target={@myself}
          class="space-y-1"
        >
          <.input field={@device_form[:hostname]} label="Hostname" />
          <.input field={@device_form[:asset_tag]} label="Asset tag" />
          <div :if={@selected.part.rack_units > 0} class="grid grid-cols-2 gap-2">
            <.input field={@device_form[:position_u]} type="number" label="Bottom U" />
            <.input
              field={@device_form[:face]}
              type="select"
              label="Face"
              options={[{"Front", "front"}, {"Rear", "rear"}]}
            />
          </div>
          <.input
            :if={@selected.part.rack_units == 0}
            field={@device_form[:zero_u_side]}
            type="select"
            label="0U side"
            options={[{"Left", "left"}, {"Right", "right"}]}
          />
          <.input field={@device_form[:notes]} label="Notes" />
          <div class="flex justify-between pt-2">
            <button
              type="button"
              class="btn btn-sm btn-ghost text-error"
              phx-click="delete_device"
              phx-target={@myself}
              data-confirm="Remove this device? Its cables are removed too."
            >
              Remove
            </button>
            <.button variant="primary" class="btn-sm">Save</.button>
          </div>
        </.form>
      </aside>
    </div>
    """
  end

  attr :form, :any
  attr :myself, :any
  attr :editing, :any

  defp rack_form(assigns) do
    ~H"""
    <div class="card bg-base-200 p-4 mb-4 max-w-2xl">
      <.form
        for={@form}
        id="rack-form"
        phx-submit="save_rack"
        phx-target={@myself}
        class="grid grid-cols-2 sm:grid-cols-3 gap-x-3"
      >
        <.input field={@form[:name]} label="Rack name" required />
        <.input field={@form[:height_u]} type="number" label="Height (U)" required />
        <.input field={@form[:location]} label="Location" />
        <.input field={@form[:max_weight_kg]} type="number" label="Weight limit (kg)" />
        <.input field={@form[:power_budget_watts]} type="number" label="Power budget (W)" />
        <div class="col-span-full flex justify-between">
          <button
            :if={@editing != :new}
            type="button"
            class="btn btn-sm btn-ghost text-error"
            phx-click="delete_rack"
            phx-value-id={@editing}
            phx-target={@myself}
            data-confirm="Delete this rack and every device in it?"
          >
            Delete rack
          </button>
          <span :if={@editing == :new}></span>
          <div class="flex gap-2">
            <button type="button" class="btn btn-sm" phx-click="cancel_rack" phx-target={@myself}>Cancel</button>
            <.button variant="primary" class="btn-sm">Save rack</.button>
          </div>
        </div>
      </.form>
    </div>
    """
  end

  attr :rack, :any
  attr :view, :string
  attr :row_px, :integer
  attr :selected_id, :any
  attr :myself, :any
  attr :stats, :map

  defp rack(assigns) do
    assigns =
      assigns
      |> assign(:mounted, Enum.reject(assigns.rack.devices, &is_nil(&1.position_u)))
      |> assign(:zero_u, Enum.filter(assigns.rack.devices, &is_nil(&1.position_u)))

    ~H"""
    <div class="shrink-0" id={"rack-#{@rack.id}"}>
      <div class="flex items-center justify-between mb-1 w-72">
        <div>
          <div class="font-semibold text-sm">{@rack.name}</div>
          <div class="text-xs opacity-60">{@rack.location}</div>
        </div>
        <button
          class="btn btn-ghost btn-xs"
          phx-click="edit_rack"
          phx-value-id={@rack.id}
          phx-target={@myself}
        >
          <.icon name="hero-cog-6-tooth" class="size-4" />
        </button>
      </div>
      <div class="text-xs opacity-70 mb-1 flex gap-3 w-72">
        <span>{@stats.used_u}/{@rack.height_u}U</span>
        <span class={@stats.over_weight && "text-error font-semibold"}>{Decimal.round(
          @stats.weight_kg,
          0
        )} kg</span>
        <span class={@stats.over_power && "text-error font-semibold"}>{@stats.power_watts} W</span>
      </div>
      <div class="flex">
        <div class="w-6 border border-base-300 border-r-0 bg-base-300/40 relative" title="0U left">
          <% side = Enum.filter(@zero_u, &(&1.zero_u_side == "left")) %>
          <.zero_u
            :for={{d, i} <- Enum.with_index(side)}
            device={d}
            index={i}
            count={length(side)}
            selected_id={@selected_id}
            myself={@myself}
          />
        </div>
        <div
          class="grid w-60 border-2 border-neutral bg-base-100 relative"
          style={"grid-template-columns: 1.75rem 1fr; grid-template-rows: repeat(#{@rack.height_u}, #{@row_px}px)"}
        >
          <%= for u <- @rack.height_u..1//-1 do %>
            <div
              class="text-[10px] tabular-nums opacity-50 text-right pr-1 border-b border-base-300 leading-[20px]"
              style={"grid-column: 1; grid-row: #{@rack.height_u - u + 1}"}
            >
              {u}
            </div>
            <div
              data-slot
              data-rack={@rack.id}
              data-u={u}
              phx-click="slot_click"
              phx-value-rack={@rack.id}
              phx-value-u={u}
              phx-target={@myself}
              class="border-b border-base-300 border-dashed hover:bg-primary/10 [&.drop-hover]:bg-primary/25"
              style={"grid-column: 2; grid-row: #{@rack.height_u - u + 1}"}
            />
          <% end %>
          <div
            :for={d <- @mounted}
            draggable="true"
            data-drag-device={d.id}
            data-ru={max(d.part.rack_units, 1)}
            phx-click="select"
            phx-value-id={d.id}
            phx-target={@myself}
            class={[
              "z-10 mx-0.5 my-px rounded-sm px-1.5 text-[11px] leading-tight overflow-hidden cursor-grab flex items-center justify-between gap-1 text-white shadow",
              category_class(d.part.category),
              d.face != @view &&
                "opacity-35 bg-[repeating-linear-gradient(45deg,transparent,transparent_4px,rgba(0,0,0,.25)_4px,rgba(0,0,0,.25)_8px)]",
              @selected_id == d.id && "ring-2 ring-offset-1 ring-warning"
            ]}
            style={"grid-column: 2; grid-row: #{@rack.height_u - Device.top_u(d) + 1} / span #{max(d.part.rack_units, 1)}"}
            title={"#{Device.display_name(d)} · #{RackDesigns.Catalog.Part.label(d.part)}#{if d.face != @view, do: " (mounted #{d.face})"}"}
          >
            <span class="truncate font-medium">{Device.display_name(d)}</span>
            <span class="opacity-80 shrink-0">{d.part.model}</span>
          </div>
        </div>
        <div class="w-6 border border-base-300 border-l-0 bg-base-300/40 relative" title="0U right">
          <% side = Enum.filter(@zero_u, &(&1.zero_u_side == "right")) %>
          <.zero_u
            :for={{d, i} <- Enum.with_index(side)}
            device={d}
            index={i}
            count={length(side)}
            selected_id={@selected_id}
            myself={@myself}
          />
        </div>
      </div>
    </div>
    """
  end

  attr :device, :any
  attr :index, :integer
  attr :count, :integer
  attr :selected_id, :any
  attr :myself, :any

  defp zero_u(assigns) do
    ~H"""
    <button
      phx-click="select"
      phx-value-id={@device.id}
      phx-target={@myself}
      class={[
        "absolute inset-x-0.5 rounded-sm bg-orange-600 text-white text-[10px] [writing-mode:vertical-rl] rotate-180 truncate",
        @selected_id == @device.id && "ring-2 ring-warning"
      ]}
      style={"top: calc(#{@index * 100 / @count}% + 4px); height: calc(#{100 / @count}% - 8px)"}
      title={Device.display_name(@device)}
    >
      {Device.display_name(@device)}
    </button>
    """
  end

  defp category_class("server"), do: "bg-sky-700"
  defp category_class("switch"), do: "bg-emerald-700"
  defp category_class("storage"), do: "bg-violet-700"
  defp category_class("patch_panel"), do: "bg-slate-600"
  defp category_class("kvm"), do: "bg-amber-700"
  defp category_class("blank"), do: "bg-neutral-500"
  defp category_class("pdu"), do: "bg-orange-600"
  defp category_class(_), do: "bg-zinc-600"
end
