defmodule RackDesignsWeb.ProjectLive.LabelsTab do
  @moduledoc "Label designations: device and cable labels, exported for Signal's text-file labels."
  use RackDesignsWeb, :live_component
  alias RackDesigns.Reports

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign(:labels, Reports.labels(assigns.project))
     |> assign_new(:type, fn -> "all" end)}
  end

  @impl true
  def handle_event("type", %{"type" => t}, socket), do: {:noreply, assign(socket, :type, t)}

  @impl true
  def render(assigns) do
    shown =
      case assigns.type do
        "all" -> assigns.labels
        "device" -> Enum.filter(assigns.labels, &(&1.type == "device"))
        "cable" -> Enum.filter(assigns.labels, &String.starts_with?(&1.type, "cable"))
      end

    assigns = assign(assigns, :shown, shown)

    ~H"""
    <div class="space-y-4">
      <div class="flex flex-wrap items-center gap-3">
        <div class="join">
          <button
            :for={{k, l} <- [{"all", "All"}, {"device", "Device labels"}, {"cable", "Cable labels"}]}
            class={["btn btn-sm join-item", @type == k && "btn-active btn-primary"]}
            phx-click="type"
            phx-value-type={k}
            phx-target={@myself}
          >
            {l}
          </button>
        </div>
        <span class="text-sm opacity-70">{length(@shown)} labels</span>
        <.link href={~p"/projects/#{@project}/export/labels"} class="btn btn-sm ml-auto">
          <.icon name="hero-arrow-down-tray" class="size-4" /> Signal label file (.txt)
        </.link>
      </div>
      <p class="text-xs opacity-70">
        Device labels come from hostname and asset tag on the Rack Elevation tab. Cable labels come
        from the Cable Designation tab. The export uses LINE_1 to LINE_3 columns for Signal text-file labels.
      </p>
      <div class="grid grid-cols-2 md:grid-cols-3 xl:grid-cols-5 gap-3">
        <div
          :for={l <- @shown}
          class={[
            "rounded border bg-base-100 p-2 font-mono text-xs leading-snug",
            label_border(l.type)
          ]}
        >
          <div class="font-bold truncate">{l.line_1}</div>
          <div class="truncate">{l.line_2}</div>
          <div class="truncate opacity-80">{l.line_3}</div>
          <div class="mt-1 text-[10px] opacity-50 font-sans">
            {humanize(String.replace(l.type, "cable_", "cable "))}
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp label_border("device"), do: "border-base-content/30"
  defp label_border("cable_power"), do: "border-error"
  defp label_border("cable_mgmt"), do: "border-secondary"
  defp label_border(_), do: "border-primary"
end
