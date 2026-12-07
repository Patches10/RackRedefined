defmodule RackDesignsWeb.ProjectLive.InstructionsTab do
  @moduledoc "Build instructions: ordered steps, each with text and an optional image."
  use RackDesignsWeb, :live_component
  import RackDesignsWeb.ProjectLive.Helpers
  alias RackDesigns.{Projects, Storage}

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:editing_id, fn -> nil end)

    socket =
      if socket.assigns[:uploads] do
        socket
      else
        allow_upload(socket, :image,
          accept: ~w(.jpg .jpeg .png .gif .webp),
          max_entries: 1,
          max_file_size: 15_000_000
        )
      end

    {:ok, socket}
  end

  @impl true
  def handle_event("validate", _params, socket), do: {:noreply, socket}

  def handle_event("new", _, socket), do: {:noreply, assign(socket, :editing_id, :new)}

  def handle_event("edit", %{"id" => id}, socket),
    do: {:noreply, assign(socket, :editing_id, int(id))}

  def handle_event("cancel", _, socket), do: {:noreply, assign(socket, :editing_id, nil)}

  def handle_event("save", %{"step" => params}, socket) do
    image =
      consume_uploaded_entries(socket, :image, fn %{path: path}, entry ->
        {:ok, Storage.store(path, entry.client_name)}
      end)

    params = if image != [], do: Map.put(params, "image_path", hd(image)), else: params

    result =
      case socket.assigns.editing_id do
        :new ->
          Projects.add_instruction_step(socket.assigns.project, params, actor(socket))

        id ->
          Projects.update_instruction_step(
            Projects.get_instruction_step!(id),
            params,
            actor(socket)
          )
      end

    case result do
      {:ok, _} -> {:noreply, assign(socket, :editing_id, nil)}
      {:error, cs} -> flash_error(cs) && {:noreply, socket}
    end
  end

  def handle_event("remove_image", %{"id" => id}, socket) do
    {:ok, _} =
      Projects.update_instruction_step(
        Projects.get_instruction_step!(int(id)),
        %{image_path: nil},
        actor(socket)
      )

    {:noreply, socket}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    {:ok, _} =
      Projects.delete_instruction_step(Projects.get_instruction_step!(int(id)), actor(socket))

    {:noreply, assign(socket, :editing_id, nil)}
  end

  def handle_event("move", %{"id" => id, "dir" => dir}, socket) do
    delta = if dir == "up", do: -1, else: 1
    Projects.move_instruction_step(socket.assigns.project, int(id), delta, actor(socket))
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="space-y-4">
      <div class="flex justify-between items-center">
        <p class="text-sm opacity-70">
          Step-by-step build instructions for the techs, with photos or diagrams.
        </p>
        <button
          :if={@editing_id != :new}
          class="btn btn-sm btn-primary"
          phx-click="new"
          phx-target={@myself}
        >
          <.icon name="hero-plus" class="size-4" /> Add step
        </button>
      </div>

      <.step_form
        :if={@editing_id == :new}
        step={%{title: "", body: "", image_path: nil, id: nil}}
        uploads={@uploads}
        myself={@myself}
      />

      <p
        :if={@project.instruction_steps == [] and @editing_id != :new}
        class="opacity-70 text-sm py-8 text-center"
      >
        No steps yet.
      </p>

      <ol class="space-y-3">
        <li :for={{s, i} <- Enum.with_index(@project.instruction_steps)} id={"step-#{s.id}"}>
          <.step_form :if={@editing_id == s.id} step={s} uploads={@uploads} myself={@myself} />
          <div :if={@editing_id != s.id} class="card bg-base-200 p-4 flex flex-row gap-4">
            <div class="text-2xl font-bold opacity-40 w-8 shrink-0">{i + 1}</div>
            <div class="flex-1 min-w-0">
              <h3 class="font-semibold">{s.title}</h3>
              <p class="whitespace-pre-line text-sm mt-1">{s.body}</p>
              <a :if={s.image_path} href={Storage.url(s.image_path)} target="_blank">
                <img
                  src={Storage.url(s.image_path)}
                  class="mt-3 max-h-72 rounded border border-base-300"
                />
              </a>
            </div>
            <div class="flex flex-col gap-1 shrink-0">
              <button
                class="btn btn-ghost btn-xs"
                phx-click="move"
                phx-value-id={s.id}
                phx-value-dir="up"
                phx-target={@myself}
                disabled={i == 0}
              >
                <.icon name="hero-chevron-up" class="size-4" />
              </button>
              <button
                class="btn btn-ghost btn-xs"
                phx-click="move"
                phx-value-id={s.id}
                phx-value-dir="down"
                phx-target={@myself}
                disabled={i == length(@project.instruction_steps) - 1}
              >
                <.icon name="hero-chevron-down" class="size-4" />
              </button>
              <button
                class="btn btn-ghost btn-xs"
                phx-click="edit"
                phx-value-id={s.id}
                phx-target={@myself}
              >
                <.icon name="hero-pencil" class="size-4" />
              </button>
            </div>
          </div>
        </li>
      </ol>
    </div>
    """
  end

  attr :step, :any
  attr :uploads, :any
  attr :myself, :any

  defp step_form(assigns) do
    ~H"""
    <form
      id={"step-form-#{@step.id || "new"}"}
      phx-submit="save"
      phx-change="validate"
      phx-target={@myself}
      class="card bg-base-200 p-4 space-y-2 border border-primary/40"
    >
      <input
        name="step[title]"
        value={@step.title}
        placeholder="Step title"
        class="input input-sm w-full"
        required
      />
      <textarea
        name="step[body]"
        rows="4"
        placeholder="Instructions"
        class="textarea textarea-sm w-full"
      >{@step.body}</textarea>
      <div class="flex flex-wrap items-center gap-3">
        <.live_file_input upload={@uploads.image} class="file-input file-input-sm" />
        <span :for={e <- @uploads.image.entries} class="text-xs">
          {e.client_name} ({e.progress}%)
          <span :for={err <- upload_errors(@uploads.image, e)} class="text-error">{upload_error(err)}</span>
        </span>
        <span :if={@step.image_path} class="text-xs flex items-center gap-2">
          <img src={Storage.url(@step.image_path)} class="h-10 rounded" /> Current image
          <button
            type="button"
            class="link text-error"
            phx-click="remove_image"
            phx-value-id={@step.id}
            phx-target={@myself}
          >remove</button>
        </span>
      </div>
      <div class="flex justify-between">
        <button
          :if={@step.id}
          type="button"
          class="btn btn-ghost btn-sm text-error"
          phx-click="delete"
          phx-value-id={@step.id}
          phx-target={@myself}
          data-confirm="Delete this step?"
        >
          Delete step
        </button>
        <span :if={!@step.id}></span>
        <div class="flex gap-2">
          <button type="button" class="btn btn-sm" phx-click="cancel" phx-target={@myself}>Cancel</button>
          <button class="btn btn-sm btn-primary">Save step</button>
        </div>
      </div>
    </form>
    """
  end

  defp upload_error(:too_large), do: "File is too large (15 MB max)"
  defp upload_error(:not_accepted), do: "Use JPG, PNG, GIF or WebP"
  defp upload_error(:too_many_files), do: "One image per step"
  defp upload_error(other), do: to_string(other)
end
