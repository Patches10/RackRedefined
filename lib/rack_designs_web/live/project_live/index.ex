defmodule RackDesignsWeb.ProjectLive.Index do
  use RackDesignsWeb, :live_view
  alias RackDesigns.Projects
  alias RackDesigns.Projects.Project

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Projects.subscribe_all()
    {:ok, socket |> assign(:page_title, "Projects") |> load()}
  end

  @impl true
  def handle_params(_params, _url, socket) do
    form =
      if socket.assigns.live_action == :new,
        do: to_form(Projects.change_project(%Project{})),
        else: nil

    {:noreply, assign(socket, :form, form)}
  end

  defp load(socket), do: assign(socket, :projects, Projects.list_projects())

  @impl true
  def handle_event("validate", %{"project" => params}, socket) do
    {:noreply,
     assign(
       socket,
       :form,
       to_form(Projects.change_project(%Project{}, params), action: :validate)
     )}
  end

  def handle_event("save", %{"project" => params}, socket) do
    case Projects.create_project(params, socket.assigns.current_user.name) do
      {:ok, p} -> {:noreply, push_navigate(socket, to: ~p"/projects/#{p}/overview")}
      {:error, cs} -> {:noreply, assign(socket, :form, to_form(cs))}
    end
  end

  @impl true
  def handle_info({:project_changed, _, _, _}, socket), do: {:noreply, load(socket)}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user}>
      <.header>
        Projects
        <:subtitle>Each project replaces one Rack Assembly design workbook.</:subtitle>
        <:actions>
          <.button variant="primary" patch={~p"/projects/new"}>
            <.icon name="hero-plus" /> New project
          </.button>
        </:actions>
      </.header>

      <div :if={@form} class="card bg-base-200 p-4 mb-6">
        <.form
          for={@form}
          id="new-project"
          phx-change="validate"
          phx-submit="save"
          class="grid sm:grid-cols-2 gap-x-4"
        >
          <.input field={@form[:name]} label="Project name" required />
          <.input field={@form[:customer]} label="Customer" />
          <.input field={@form[:site]} label="Site" />
          <.input field={@form[:deal_number]} label="Deal # (AHD#)" />
          <div class="sm:col-span-2 flex gap-2 justify-end">
            <.button patch={~p"/"}>Cancel</.button>
            <.button variant="primary" phx-disable-with="Creating...">Create project</.button>
          </div>
        </.form>
      </div>

      <div :if={@projects == []} class="text-center py-16 opacity-70">
        No projects yet. Create the first one to start designing.
      </div>

      <.table
        :if={@projects != []}
        id="projects"
        rows={@projects}
        row_click={&JS.navigate(~p"/projects/#{&1}/overview")}
      >
        <:col :let={p} label="Project"><span class="font-medium">{p.name}</span></:col>
        <:col :let={p} label="Customer">{p.customer}</:col>
        <:col :let={p} label="Site">{p.site}</:col>
        <:col :let={p} label="Deal #">{p.deal_number}</:col>
        <:col :let={p} label="Racks">{p.rack_count}</:col>
        <:col :let={p} label="Rev">R{p.revision}</:col>
        <:col :let={p} label="Status"><.status_badge status={p.status} /></:col>
        <:col :let={p} label="Updated">{Calendar.strftime(p.updated_at, "%b %d, %Y")}</:col>
      </.table>
    </Layouts.app>
    """
  end
end
