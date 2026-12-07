defmodule RackDesignsWeb.ProjectLive.BomTab do
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.{Projects, Reports, Catalog}
  alias RackDesigns.Catalog.Part

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign(:bom, Reports.bom(assigns.project))
     |> assign(:parts, Catalog.list_parts())
     |> assign_new(:form, fn ->
       to_form(%{"part_id" => "", "quantity" => "1", "notes" => ""}, as: :item)
     end)}
  end

  @impl true
  def handle_event("add", %{"item" => params}, socket) do
    case Projects.add_bom_item(socket.assigns.project, params, actor(socket)) do
      {:ok, _} ->
        {:noreply,
         assign(
           socket,
           :form,
           to_form(%{"part_id" => "", "quantity" => "1", "notes" => ""}, as: :item)
         )}

      {:error, cs} ->
        flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("qty", %{"id" => id, "value" => qty}, socket) do
    item = Projects.get_bom_item!(int(id))

    case Projects.update_bom_item(item, %{quantity: qty}, actor(socket)) do
      {:ok, _} -> {:noreply, socket}
      {:error, cs} -> flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("remove", %{"id" => id}, socket) do
    {:ok, _} = Projects.delete_bom_item(Projects.get_bom_item!(int(id)), actor(socket))
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="space-y-6">
      <div class="card bg-base-200 p-5">
        <div class="flex justify-between items-center mb-2">
          <div>
            <h2 class="font-semibold">Bill of materials</h2>
            <p class="text-xs opacity-70">
              Built automatically from the rack elevation, loose items below and the cable plan.
            </p>
          </div>
          <.link href={~p"/projects/#{@project}/export/bom"} class="btn btn-sm">
            <.icon name="hero-arrow-down-tray" class="size-4" /> CSV
          </.link>
        </div>
        <table class="table table-sm" id="bom-table">
          <thead>
            <tr>
              <th>Part number</th><th>Description</th><th>Category</th><th class="text-right">
                In racks
              </th><th class="text-right">Loose</th><th class="text-right">Qty</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={r <- @bom}>
              <td class="font-mono text-xs">{r.part_number || "—"}</td>
              <td>{r.description}</td>
              <td>{humanize(r.category)}</td>
              <td class="text-right tabular-nums">{r.placed}</td>
              <td class="text-right tabular-nums">{r.loose}</td>
              <td class="text-right tabular-nums font-semibold">{r.quantity}</td>
            </tr>
            <tr :if={@bom == []}>
              <td colspan="6" class="opacity-60">Nothing yet.</td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="card bg-base-200 p-5">
        <h2 class="font-semibold mb-1">Loose items</h2>
        <p class="text-xs opacity-70 mb-3">
          Rails, enclosures, spares, accessories: anything not placed in a rack.
        </p>
        <table class="table table-sm mb-3">
          <thead>
            <tr>
              <th>Part</th><th class="w-28">Qty</th><th>Notes</th><th></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={i <- @project.bom_items} id={"bom-item-#{i.id}"}>
              <td>
                {Part.label(i.part)}
                <span class="font-mono text-xs opacity-60">{i.part.part_number}</span>
              </td>
              <td>
                <input
                  type="number"
                  min="1"
                  value={i.quantity}
                  class="input input-xs w-20"
                  phx-blur="qty"
                  phx-value-id={i.id}
                  phx-target={@myself}
                />
              </td>
              <td>{i.notes}</td>
              <td class="text-right">
                <button
                  class="btn btn-ghost btn-xs"
                  phx-click="remove"
                  phx-value-id={i.id}
                  phx-target={@myself}
                >
                  <.icon name="hero-trash" class="size-4" />
                </button>
              </td>
            </tr>
          </tbody>
        </table>
        <.form
          for={@form}
          id="bom-add"
          phx-submit="add"
          phx-target={@myself}
          class="flex flex-wrap gap-2 items-end"
        >
          <div class="flex-1 min-w-60">
            <.input
              field={@form[:part_id]}
              type="select"
              label="Part"
              prompt="Choose a part"
              options={Enum.map(@parts, &{"#{Part.label(&1)} (#{&1.part_number})", &1.id})}
              required
            />
          </div>
          <div class="w-24">
            <.input field={@form[:quantity]} type="number" label="Qty" min="1" />
          </div>
          <div class="flex-1 min-w-40"><.input field={@form[:notes]} label="Notes" /></div>
          <.button variant="primary" class="mb-2">Add</.button>
        </.form>
      </div>
    </div>
    """
  end
end
