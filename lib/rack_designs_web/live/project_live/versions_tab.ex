defmodule RackDesignsWeb.ProjectLive.VersionsTab do
  @moduledoc "Version notes: a log of design changes, optionally bumping the revision."
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.Projects

  @impl true
  def update(assigns, socket), do: {:ok, assign(socket, assigns)}

  @impl true
  def handle_event("add", %{"note" => params}, socket) do
    bump = params["bump"] == "true"

    case Projects.add_version_note(socket.assigns.project, params, actor(socket), bump: bump) do
      {:ok, _} -> {:noreply, socket}
      {:error, cs} -> flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    {:ok, _} = Projects.delete_version_note(Projects.get_version_note!(int(id)), actor(socket))
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="space-y-4">
      <form
        id="version-form"
        phx-submit="add"
        phx-target={@myself}
        class="card bg-base-200 p-4 space-y-2"
      >
        <h3 class="font-semibold">
          Add a version note
          <span class="font-normal text-sm opacity-70">(current revision R{@project.revision})</span>
        </h3>
        <input
          name="note[summary]"
          placeholder="Summary, e.g. Moved storage to R02, added mgmt cabling"
          class="input input-sm w-full"
          required
        />
        <textarea
          name="note[body]"
          rows="3"
          placeholder="Details (optional)"
          class="textarea textarea-sm w-full"
        ></textarea>
        <div class="flex justify-between items-center">
          <label class="label text-sm gap-2">
            <input type="checkbox" name="note[bump]" value="true" class="checkbox checkbox-sm" />
            Start revision R{@project.revision + 1} with this note
          </label>
          <button class="btn btn-sm btn-primary">Add note</button>
        </div>
      </form>

      <p :if={@project.version_notes == []} class="opacity-70 text-sm">No version notes yet.</p>

      <ul class="timeline timeline-vertical timeline-compact">
        <li :for={n <- @project.version_notes} id={"note-#{n.id}"}>
          <hr />
          <div class="timeline-middle">
            <span class="badge badge-sm badge-outline">R{n.revision}</span>
          </div>
          <div class="timeline-end card bg-base-200 p-3 mb-3 w-full">
            <div class="flex justify-between gap-2">
              <div class="font-medium">{n.summary}</div>
              <button
                class="btn btn-ghost btn-xs"
                phx-click="delete"
                phx-value-id={n.id}
                phx-target={@myself}
                data-confirm="Delete this note?"
              >
                <.icon name="hero-trash" class="size-4" />
              </button>
            </div>
            <p :if={n.body} class="text-sm whitespace-pre-line">{n.body}</p>
            <div class="text-xs opacity-60 mt-1">
              {n.author} · {Calendar.strftime(n.inserted_at, "%b %d, %Y %H:%M UTC")}
            </div>
          </div>
          <hr />
        </li>
      </ul>
    </div>
    """
  end
end
