defmodule RackDesignsWeb.CatalogLive.Index do
  @moduledoc "The shared parts catalog: what can be placed in racks or added to a BOM."
  use RackDesignsWeb, :live_view
  alias RackDesigns.Catalog
  alias RackDesigns.Catalog.{Part, PortSpec}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Catalog.subscribe()
    {:ok, socket |> assign(page_title: "Parts catalog", search: "", category: "") |> load()}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {part, form} =
      case socket.assigns.live_action do
        :new ->
          p = %Part{}
          {p, to_form(Catalog.change_part(p))}

        :edit ->
          p = Catalog.get_part!(params["id"])
          {p, to_form(Catalog.change_part(p))}

        :index ->
          {nil, nil}
      end

    {:noreply, assign(socket, part: part, form: form)}
  end

  defp load(socket) do
    assign(
      socket,
      :parts,
      Catalog.list_parts(search: socket.assigns.search, category: socket.assigns.category)
    )
  end

  @impl true
  def handle_event("filter", params, socket) do
    {:noreply,
     socket |> assign(search: params["q"] || "", category: params["category"] || "") |> load()}
  end

  def handle_event("validate", %{"part" => params}, socket) do
    {:noreply,
     assign(
       socket,
       :form,
       to_form(Catalog.change_part(socket.assigns.part, params), action: :validate)
     )}
  end

  def handle_event("save", %{"part" => params}, socket) do
    result =
      case socket.assigns.live_action do
        :new -> Catalog.create_part(params)
        :edit -> Catalog.update_part(socket.assigns.part, params)
      end

    case result do
      {:ok, _} ->
        {:noreply, socket |> put_flash(:info, "Part saved.") |> push_patch(to: ~p"/catalog")}

      {:error, cs} ->
        {:noreply, assign(socket, :form, to_form(cs))}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    case Catalog.delete_part(Catalog.get_part!(id)) do
      {:ok, _} ->
        {:noreply, socket |> put_flash(:info, "Part deleted.") |> push_patch(to: ~p"/catalog")}

      {:error, cs} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Can't delete: " <> RackDesignsWeb.ProjectLive.Helpers.error_text(cs)
         )}
    end
  end

  @impl true
  def handle_info({:catalog_changed, _}, socket), do: {:noreply, load(socket)}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user}>
      <.header>
        Parts catalog
        <:subtitle>
          Shared by every project. Ports listed here drive the cable plan and port mapping.
        </:subtitle>
        <:actions>
          <.button variant="primary" patch={~p"/catalog/new"}><.icon name="hero-plus" /> New part</.button>
        </:actions>
      </.header>

      <div :if={@form} class="card bg-base-200 p-5 mb-6">
        <h2 class="font-semibold mb-2">
          {if @live_action == :new, do: "New part", else: "Edit #{@part.part_number}"}
        </h2>
        <.form
          for={@form}
          id="part-form"
          phx-change="validate"
          phx-submit="save"
          class="grid sm:grid-cols-2 lg:grid-cols-4 gap-x-3"
        >
          <.input field={@form[:part_number]} label="Part number" required />
          <.input field={@form[:manufacturer]} label="Manufacturer" />
          <.input field={@form[:model]} label="Model" />
          <.input
            field={@form[:category]}
            type="select"
            label="Category"
            options={Enum.map(Part.categories(), &{humanize(&1), &1})}
          />
          <.input field={@form[:rack_units]} type="number" label="Rack units (0 = 0U/loose)" />
          <.input field={@form[:weight_kg]} type="number" step="0.1" label="Weight (kg)" />
          <.input field={@form[:power_watts]} type="number" label="Power draw (W)" />
          <.input field={@form[:description]} label="Description" />
          <div class="sm:col-span-2 lg:col-span-4">
            <.input
              field={@form[:port_spec]}
              type="textarea"
              label="Ports"
              placeholder="Eth1/1-48:data:SFP28, mgmt0:mgmt:RJ45, PSU1-2:power:C14"
            />
            <p class="text-xs opacity-70 -mt-1 mb-2">
              Comma-separated <code>name:type:media</code>. Type is data, mgmt or power. A number range like
              <code>Eth1/1-48</code>
              expands to 48 ports.
              <span :if={@form[:port_spec].value not in [nil, ""]}>
                Preview: {length(PortSpec.ports(@form[:port_spec].value))} ports.
              </span>
            </p>
          </div>
          <div class="sm:col-span-2 lg:col-span-4 flex justify-between">
            <button
              :if={@live_action == :edit}
              type="button"
              class="btn btn-ghost btn-sm text-error"
              phx-click="delete"
              phx-value-id={@part.id}
              data-confirm="Delete this part from the catalog?"
            >
              Delete part
            </button>
            <span :if={@live_action == :new}></span>
            <div class="flex gap-2">
              <.button patch={~p"/catalog"}>Cancel</.button>
              <.button variant="primary" phx-disable-with="Saving...">Save part</.button>
            </div>
          </div>
        </.form>
      </div>

      <form id="catalog-filter" phx-change="filter" class="flex gap-2 mb-3" onsubmit="return false">
        <input
          name="q"
          value={@search}
          placeholder="Search"
          class="input input-sm"
          phx-debounce="200"
        />
        <select name="category" class="select select-sm">
          <option value="">All categories</option>
          <option :for={c <- Part.categories()} value={c} selected={@category == c}>
            {humanize(c)}
          </option>
        </select>
      </form>

      <.table id="parts" rows={@parts} row_click={&JS.patch(~p"/catalog/#{&1}/edit")}>
        <:col :let={p} label="Part number">
          <span class="font-mono text-xs">{p.part_number}</span>
        </:col>
        <:col :let={p} label="Part">
          {Part.label(p)}
          <div class="text-xs opacity-60">{p.description}</div>
        </:col>
        <:col :let={p} label="Category">{humanize(p.category)}</:col>
        <:col :let={p} label="Size">{if p.rack_units == 0, do: "0U", else: "#{p.rack_units}U"}</:col>
        <:col :let={p} label="Weight">{p.weight_kg && "#{p.weight_kg} kg"}</:col>
        <:col :let={p} label="Power">{p.power_watts && "#{p.power_watts} W"}</:col>
        <:col :let={p} label="Ports">{length(PortSpec.ports(p.port_spec))}</:col>
      </.table>
    </Layouts.app>
    """
  end
end
