defmodule RackDesignsWeb.ProjectLive.CableCountsTab do
  @moduledoc "Cable counts for power and data, for ordering and kitting."
  use RackDesignsWeb, :live_component
  alias RackDesigns.Reports

  @impl true
  def update(assigns, socket) do
    counts = Reports.cable_counts(assigns.project)

    {:ok,
     socket
     |> assign(assigns)
     |> assign(:counts, counts)
     |> assign(:totals, Reports.cable_totals(assigns.project))
     |> assign(:by_kind, Enum.group_by(counts, & &1.kind))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="space-y-6">
      <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <.stat label="Total cables" value={Enum.sum(Map.values(@totals))} />
        <.stat label="Power" value={Map.get(@totals, "power", 0)} />
        <.stat label="Data" value={Map.get(@totals, "data", 0)} />
        <.stat label="Management" value={Map.get(@totals, "mgmt", 0)} />
      </div>
      <p :if={@counts == []} class="opacity-70 text-sm">
        No cables yet. Add them on the Cable Plan tab.
      </p>
      <div :for={kind <- ["power", "data", "mgmt"]} :if={@by_kind[kind]} class="card bg-base-200 p-5">
        <h2 class="font-semibold mb-2">
          {humanize(if kind == "mgmt", do: "management", else: kind)} cables
        </h2>
        <table class="table table-sm">
          <thead>
            <tr>
              <th>Media / cable</th><th>Length</th><th>Color</th><th class="text-right">Count</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={r <- @by_kind[kind]}>
              <td>{r.media || "Unspecified"}</td>
              <td>{Reports.fmt_len(r.length_m)}</td>
              <td>
                <span :if={r.color} class="inline-flex items-center gap-1">
                  <span
                    class="size-3 rounded-full border border-base-content/20"
                    style={"background:#{swatch(r.color)}"}
                  />
                  {r.color}
                </span>
              </td>
              <td class="text-right tabular-nums font-semibold">{r.count}</td>
            </tr>
            <tr class="font-semibold">
              <td colspan="3">Total</td>
              <td class="text-right tabular-nums">
                {Enum.sum(Enum.map(@by_kind[kind], & &1.count))}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    """
  end
end
