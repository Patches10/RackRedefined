defmodule RackDesignsWeb.ProjectLive.OverviewTab do
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.{Projects, Reports}
  alias RackDesigns.Projects.Project

  @impl true
  def update(assigns, socket) do
    socket = assign(socket, assigns)

    {:ok,
     socket
     |> assign(:summary, Reports.summary(assigns.project))
     |> assign(:rack_stats, Enum.map(assigns.project.racks, &{&1, Reports.rack_stats(&1)}))
     |> assign_new(:editing, fn -> false end)
     |> assign_new(:form, fn -> to_form(Projects.change_project(assigns.project)) end)}
  end

  @impl true
  def handle_event("edit", _, socket) do
    {:noreply,
     assign(socket, editing: true, form: to_form(Projects.change_project(socket.assigns.project)))}
  end

  def handle_event("cancel", _, socket), do: {:noreply, assign(socket, :editing, false)}

  def handle_event("validate", %{"project" => params}, socket) do
    cs = Projects.change_project(socket.assigns.project, params)
    {:noreply, assign(socket, :form, to_form(cs, action: :validate))}
  end

  def handle_event("save", %{"project" => params}, socket) do
    case Projects.update_project(socket.assigns.project, params, actor(socket)) do
      {:ok, _} -> {:noreply, assign(socket, :editing, false)}
      {:error, cs} -> {:noreply, assign(socket, :form, to_form(cs))}
    end
  end

  def handle_event("status", %{"status" => status}, socket) do
    case Projects.update_project(socket.assigns.project, %{status: status}, actor(socket)) do
      {:ok, _} -> {:noreply, socket}
      {:error, cs} -> flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("delete", _, socket) do
    {:ok, _} = Projects.delete_project(socket.assigns.project, actor(socket))
    {:noreply, push_navigate(socket, to: ~p"/")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="space-y-6">
      <div class="grid grid-cols-2 lg:grid-cols-5 gap-3">
        <.stat label="Racks" value={@summary.racks} />
        <.stat label="Devices" value={@summary.devices} />
        <.stat
          label="Cables"
          value={@summary.cables}
          sub={Enum.map_join(@summary.cable_totals, " · ", fn {k, v} -> "#{v} #{k}" end)}
        />
        <.stat
          label="Checklist"
          value={"#{@summary.checklist_percent}%"}
          sub={"#{@summary.checklist_done}/#{@summary.checklist_total} done"}
        />
        <.stat
          label="Data harvest"
          value={"#{@summary.harvest_percent}%"}
          sub="required fields filled"
        />
      </div>

      <div class="grid lg:grid-cols-3 gap-6">
        <div class="lg:col-span-2 card bg-base-200 p-5">
          <div class="flex justify-between items-center mb-3">
            <h2 class="font-semibold">Project details</h2>
            <button :if={!@editing} class="btn btn-sm" phx-click="edit" phx-target={@myself}>
              <.icon name="hero-pencil-square" class="size-4" /> Edit
            </button>
          </div>

          <.form
            :if={@editing}
            for={@form}
            id="project-form"
            phx-change="validate"
            phx-submit="save"
            phx-target={@myself}
            class="grid sm:grid-cols-2 gap-x-4"
          >
            <.input field={@form[:name]} label="Project name" required />
            <.input field={@form[:customer]} label="Customer" />
            <.input field={@form[:site]} label="Site" />
            <.input field={@form[:due_date]} type="date" label="Due date" />
            <.input field={@form[:deal_number]} label="Deal # (Salesforce AHD#)" />
            <.input field={@form[:sales_order]} label="Signal sales order #" />
            <.input field={@form[:jira_key]} label="Jira issue key" />
            <.input
              field={@form[:cable_label_scheme]}
              type="select"
              label="Cable designation scheme"
              options={[
                {"Sequential (D0001, P0001)", "sequential"},
                {"Location (R01-U40-Eth1/1)", "location"}
              ]}
            />
            <div class="sm:col-span-2">
              <.input field={@form[:description]} type="textarea" label="Scope / notes" />
            </div>
            <div class="sm:col-span-2 flex justify-end gap-2">
              <button type="button" class="btn" phx-click="cancel" phx-target={@myself}>Cancel</button>
              <.button variant="primary" phx-disable-with="Saving...">Save</.button>
            </div>
          </.form>

          <dl :if={!@editing} class="grid sm:grid-cols-2 gap-x-6 gap-y-2 text-sm">
            <.detail label="Customer" value={@project.customer} />
            <.detail label="Site" value={@project.site} />
            <.detail label="Deal #" value={@project.deal_number} />
            <.detail label="Signal SO #" value={@project.sales_order} />
            <.detail label="Jira" value={@project.jira_key} />
            <.detail
              label="Due date"
              value={@project.due_date && Calendar.strftime(@project.due_date, "%b %d, %Y")}
            />
            <.detail label="Cable designation" value={humanize(@project.cable_label_scheme)} />
            <div class="sm:col-span-2">
              <dt class="opacity-60">Scope / notes</dt>
              <dd class="whitespace-pre-line">{@project.description || "None"}</dd>
            </div>
          </dl>
        </div>

        <div class="space-y-4">
          <div class="card bg-base-200 p-5">
            <h2 class="font-semibold mb-2">Status</h2>
            <div class="join join-vertical w-full">
              <button
                :for={s <- Project.statuses()}
                class={[
                  "btn btn-sm join-item justify-start",
                  @project.status == s && "btn-active btn-primary"
                ]}
                phx-click="status"
                phx-value-status={s}
                phx-target={@myself}
              >
                {humanize(s)}
              </button>
            </div>
          </div>

          <div class="card bg-base-200 p-5">
            <h2 class="font-semibold mb-2">Exports</h2>
            <div class="flex flex-col gap-1 text-sm">
              <.link
                :for={{k, l} <- exports()}
                href={~p"/projects/#{@project}/export/#{k}"}
                class="link link-hover flex items-center gap-2"
              >
                <.icon name="hero-arrow-down-tray" class="size-4" /> {l}
              </.link>
            </div>
          </div>
        </div>
      </div>

      <div class="card bg-base-200 p-5">
        <h2 class="font-semibold mb-2">Racks</h2>
        <p :if={@rack_stats == []} class="text-sm opacity-70">
          No racks yet. Add one on the
          <.link patch={~p"/projects/#{@project}/elevation"} class="link">Rack Elevation</.link>
          tab.
        </p>
        <table :if={@rack_stats != []} class="table table-sm">
          <thead>
            <tr>
              <th>Rack</th><th>Location</th><th>U used</th><th>Weight</th><th>Power</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={{r, s} <- @rack_stats}>
              <td class="font-medium">{r.name}</td>
              <td>{r.location}</td>
              <td>{s.used_u} / {r.height_u}U</td>
              <td class={s.over_weight && "text-error font-semibold"}>
                {Decimal.round(s.weight_kg, 1)} kg{r.max_weight_kg && " / #{r.max_weight_kg}"}
              </td>
              <td class={s.over_power && "text-error font-semibold"}>
                {s.power_watts} W{r.power_budget_watts && " / #{r.power_budget_watts}"}
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="card bg-base-200 p-5">
        <h2 class="font-semibold mb-2">Design checks</h2>
        <p :if={@summary.issues == []} class="text-sm text-success flex items-center gap-2">
          <.icon name="hero-check-circle" class="size-5" /> No problems found.
        </p>
        <ul class="space-y-1 text-sm">
          <li :for={{level, msg} <- @summary.issues} class="flex items-start gap-2">
            <.icon
              name={if level == :error, do: "hero-x-circle", else: "hero-exclamation-triangle"}
              class={[
                "size-5 shrink-0",
                level == :error && "text-error",
                level == :warning && "text-warning"
              ]}
            />
            {msg}
          </li>
        </ul>
      </div>

      <div class="text-right">
        <button
          class="btn btn-ghost btn-sm text-error"
          phx-click="delete"
          phx-target={@myself}
          data-confirm="Delete this project and everything in it? This can't be undone."
        >
          Delete project
        </button>
      </div>
    </div>
    """
  end

  attr :label, :string
  attr :value, :any

  defp detail(assigns) do
    ~H"""
    <div>
      <dt class="opacity-60">{@label}</dt>
      <dd>{if @value in [nil, ""], do: "None", else: @value}</dd>
    </div>
    """
  end

  defp exports do
    [
      {"bom", "BOM (CSV)"},
      {"cable_plan", "Cable plan (CSV)"},
      {"port_map", "Port map (CSV)"},
      {"labels", "Labels for Signal (TXT)"},
      {"harvest", "Data harvest (CSV)"}
    ]
  end
end
