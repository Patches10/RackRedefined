defmodule RackDesignsWeb.ProjectLive.Show do
  @moduledoc """
  The project workspace. Each workbook sheet is a tab, rendered by its own
  LiveComponent in `RackDesignsWeb.ProjectLive.*Tab`.

  Collaboration: the page subscribes to the project's PubSub topic and
  reloads when anyone changes anything, and Presence shows who else is in
  the project and on which tab.
  """
  use RackDesignsWeb, :live_view
  alias RackDesigns.Projects
  alias RackDesignsWeb.Presence
  alias RackDesignsWeb.ProjectLive

  @tabs [
    {"overview", "Overview", "hero-home", ProjectLive.OverviewTab},
    {"elevation", "Rack Elevation", "hero-server-stack", ProjectLive.ElevationTab},
    {"bom", "BOM", "hero-list-bullet", ProjectLive.BomTab},
    {"cable_plan", "Cable Plan", "hero-arrows-right-left", ProjectLive.CablePlanTab},
    {"designations", "Cable Designation", "hero-hashtag", ProjectLive.DesignationsTab},
    {"port_map", "Port Mapping", "hero-table-cells", ProjectLive.PortMapTab},
    {"cable_counts", "Cable Counts", "hero-calculator", ProjectLive.CableCountsTab},
    {"labels", "Label Designations", "hero-tag", ProjectLive.LabelsTab},
    {"harvest", "Data Harvesting", "hero-clipboard-document-list", ProjectLive.HarvestTab},
    {"instructions", "Build Instructions", "hero-photo", ProjectLive.InstructionsTab},
    {"checklist", "Tech Checklist", "hero-check-badge", ProjectLive.ChecklistTab},
    {"versions", "Version Notes", "hero-clock", ProjectLive.VersionsTab}
  ]

  def tabs, do: @tabs

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    project = Projects.get_project!(id)

    if connected?(socket) do
      Projects.subscribe(project.id)
      Phoenix.PubSub.subscribe(RackDesigns.PubSub, presence_topic(project.id))
    end

    {:ok,
     socket
     |> assign(
       project: project,
       page_title: project.name,
       viewers: [],
       last_change: nil,
       tracked?: false
     )}
  end

  @impl true
  def handle_params(params, _url, socket) do
    tab = params["tab"] || "overview"
    tab = if List.keymember?(@tabs, tab, 0), do: tab, else: "overview"
    {:noreply, socket |> assign(:tab, tab) |> track_presence(tab)}
  end

  defp presence_topic(id), do: "presence:project:#{id}"

  defp track_presence(socket, tab) do
    if connected?(socket) do
      topic = presence_topic(socket.assigns.project.id)
      user = socket.assigns.current_user
      meta = %{name: user.name, color: user.color, tab: tab}

      if socket.assigns.tracked? do
        Presence.update(self(), topic, socket.id, meta)
      else
        Presence.track(self(), topic, socket.id, meta)
      end

      socket |> assign(:tracked?, true) |> assign_viewers()
    else
      socket
    end
  end

  defp assign_viewers(socket) do
    viewers =
      socket.assigns.project.id
      |> presence_topic()
      |> Presence.list()
      |> Enum.flat_map(fn {_id, %{metas: metas}} -> metas end)
      |> Enum.uniq_by(&{&1.name, &1.tab})

    assign(socket, :viewers, viewers)
  end

  @impl true
  def handle_info({:project_changed, _id, :project, _actor} = msg, socket) do
    case RackDesigns.Repo.get(RackDesigns.Projects.Project, socket.assigns.project.id) do
      nil ->
        {:noreply,
         socket |> put_flash(:error, "This project was deleted.") |> push_navigate(to: ~p"/")}

      _ ->
        reload(socket, msg)
    end
  end

  def handle_info({:project_changed, _, _, _} = msg, socket), do: reload(socket, msg)

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    {:noreply, assign_viewers(socket)}
  end

  def handle_info({:flash, kind, msg}, socket), do: {:noreply, put_flash(socket, kind, msg)}

  defp reload(socket, {:project_changed, _, section, actor}) do
    {:noreply,
     socket
     |> assign(:project, Projects.get_project!(socket.assigns.project.id))
     |> assign(:last_change, {section, actor, DateTime.utc_now()})}
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :tab_module, tab_module(assigns.tab))

    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} wide>
      <div class="flex flex-wrap items-start justify-between gap-4 mb-3">
        <div>
          <div class="text-xs opacity-60">
            <.link navigate={~p"/"} class="link link-hover">Projects</.link> /
          </div>
          <h1 class="text-2xl font-semibold flex items-center gap-3">
            {@project.name}
            <.status_badge status={@project.status} />
            <span class="badge badge-sm badge-outline">Rev R{@project.revision}</span>
          </h1>
          <div class="text-sm opacity-70">
            {Enum.reject([@project.customer, @project.site, @project.deal_number], &(&1 in [nil, ""]))
            |> Enum.join(" · ")}
          </div>
        </div>
        <div class="flex flex-col items-end gap-1">
          <div class="flex -space-x-2" id="viewers">
            <span
              :for={v <- Enum.uniq_by(@viewers, & &1.name)}
              class="size-8 rounded-full grid place-items-center text-xs font-bold text-white ring-2 ring-base-100 tooltip tooltip-bottom"
              style={"background:#{v.color}"}
              data-tip={"#{v.name} · #{tab_label(v.tab)}"}
            >
              {Layouts.initials(v.name)}
            </span>
          </div>
          <div :if={@last_change} class="text-xs opacity-60" id="last-change">
            {last_change_text(@last_change)}
          </div>
        </div>
      </div>

      <div class="flex gap-4">
        <nav class="w-52 shrink-0 hidden md:block">
          <ul class="menu menu-sm bg-base-200 rounded-box w-full">
            <li :for={{key, label, icon, _} <- tabs()}>
              <.link patch={~p"/projects/#{@project}/#{key}"} class={[@tab == key && "menu-active"]}>
                <.icon name={icon} class="size-4" />
                <span class="flex-1">{label}</span>
                <span class="flex -space-x-1">
                  <span
                    :for={
                      v <- Enum.filter(@viewers, &(&1.tab == key and &1.name != @current_user.name))
                    }
                    class="size-2.5 rounded-full ring-1 ring-base-200"
                    style={"background:#{v.color}"}
                    title={v.name}
                  />
                </span>
              </.link>
            </li>
          </ul>
        </nav>
        <div class="md:hidden w-full mb-2">
          <select class="select select-sm w-full" onchange="window.location = this.value">
            <option
              :for={{key, label, _, _} <- tabs()}
              value={~p"/projects/#{@project}/#{key}"}
              selected={@tab == key}
            >
              {label}
            </option>
          </select>
        </div>

        <section class="flex-1 min-w-0">
          <.live_component
            module={@tab_module}
            id={"tab-#{@tab}"}
            project={@project}
            current_user={@current_user}
          />
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp tab_module(tab), do: @tabs |> List.keyfind(tab, 0) |> elem(3)

  defp tab_label(tab) do
    case List.keyfind(@tabs, tab, 0) do
      {_, label, _, _} -> label
      _ -> tab
    end
  end

  defp last_change_text({section, actor, _at}) do
    who = actor || "Someone"
    "#{who} updated #{section_name(section)}"
  end

  defp section_name(:project), do: "the project details"
  defp section_name(:elevation), do: "the rack elevation"
  defp section_name(:cabling), do: "the cable plan"
  defp section_name(:bom), do: "the BOM"
  defp section_name(:harvest), do: "data harvesting"
  defp section_name(:instructions), do: "build instructions"
  defp section_name(:checklist), do: "the checklist"
  defp section_name(:versions), do: "version notes"
  defp section_name(other), do: to_string(other)
end
