defmodule RackDesignsWeb.ProjectLive.ChecklistTab do
  @moduledoc "Engineering technician checklist with sign-off name and time."
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.Projects

  @impl true
  def update(assigns, socket), do: {:ok, assign(socket, assigns)}

  @impl true
  def handle_event("toggle", %{"id" => id}, socket) do
    {:ok, _} =
      Projects.toggle_checklist_item(Projects.get_checklist_item!(int(id)), actor(socket))

    {:noreply, socket}
  end

  def handle_event("add", %{"item" => params}, socket) do
    case Projects.add_checklist_item(socket.assigns.project, params, actor(socket)) do
      {:ok, _} -> {:noreply, socket}
      {:error, cs} -> flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    {:ok, _} =
      Projects.delete_checklist_item(Projects.get_checklist_item!(int(id)), actor(socket))

    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    items = assigns.project.checklist_items
    sections = items |> Enum.map(&(&1.section || "General")) |> Enum.uniq()
    done = Enum.count(items, & &1.done)
    assigns = assign(assigns, sections: sections, done: done, total: length(items))

    ~H"""
    <div class="space-y-4">
      <div class="flex items-center gap-3">
        <progress class="progress progress-success w-48" value={@done} max={max(@total, 1)}></progress>
        <span class="text-sm">{@done} of {@total} complete</span>
      </div>

      <div :for={section <- @sections} class="card bg-base-200 p-4">
        <h3 class="font-semibold mb-2">{section}</h3>
        <ul class="space-y-1">
          <li
            :for={i <- Enum.filter(@project.checklist_items, &((&1.section || "General") == section))}
            id={"chk-#{i.id}"}
            class="flex items-center gap-3 group"
          >
            <input
              type="checkbox"
              class="checkbox checkbox-sm checkbox-success"
              checked={i.done}
              phx-click="toggle"
              phx-value-id={i.id}
              phx-target={@myself}
            />
            <span class={["flex-1 text-sm", i.done && "line-through opacity-60"]}>{i.text}</span>
            <span :if={i.done} class="text-xs opacity-70">
              {i.done_by} · {i.done_at && Calendar.strftime(i.done_at, "%b %d %H:%M UTC")}
            </span>
            <button
              class="btn btn-ghost btn-xs opacity-0 group-hover:opacity-100"
              phx-click="delete"
              phx-value-id={i.id}
              phx-target={@myself}
            >
              <.icon name="hero-trash" class="size-4" />
            </button>
          </li>
        </ul>
      </div>

      <form
        id="checklist-add"
        phx-submit="add"
        phx-target={@myself}
        class="card bg-base-200 p-4 flex flex-row flex-wrap gap-2 items-end"
      >
        <input
          name="item[section]"
          list="chk-sections"
          placeholder="Section (e.g. QC)"
          class="input input-sm w-40"
        />
        <datalist id="chk-sections"><option :for={s <- @sections} value={s} /></datalist>
        <input
          name="item[text]"
          placeholder="New checklist item"
          class="input input-sm flex-1 min-w-60"
          required
        />
        <button class="btn btn-sm btn-primary">Add item</button>
      </form>
    </div>
    """
  end
end
