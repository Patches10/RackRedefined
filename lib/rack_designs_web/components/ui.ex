defmodule RackDesignsWeb.UI do
  @moduledoc "Small shared components for the rack design screens."
  use Phoenix.Component

  attr :status, :string, required: true

  def status_badge(assigns) do
    ~H"""
    <span class={[
      "badge badge-sm",
      @status == "draft" && "badge-ghost",
      @status == "in_review" && "badge-warning",
      @status == "approved" && "badge-success",
      @status == "released" && "badge-info"
    ]}>{humanize(@status)}</span>
    """
  end

  attr :kind, :string, required: true

  def kind_badge(assigns) do
    ~H"""
    <span class={[
      "badge badge-sm font-mono",
      @kind == "power" && "badge-error badge-outline",
      @kind == "data" && "badge-primary badge-outline",
      @kind == "mgmt" && "badge-secondary badge-outline"
    ]}>{@kind}</span>
    """
  end

  attr :value, :any, required: true
  attr :label, :string, required: true
  attr :sub, :string, default: nil

  def stat(assigns) do
    ~H"""
    <div class="card bg-base-200 p-4">
      <div class="text-xs uppercase tracking-wide opacity-60">{@label}</div>
      <div class="text-2xl font-semibold tabular-nums">{@value}</div>
      <div :if={@sub} class="text-xs opacity-70">{@sub}</div>
    </div>
    """
  end

  def humanize(nil), do: ""
  def humanize(s), do: s |> to_string() |> String.replace("_", " ") |> String.capitalize()

  @doc "Color swatch for common cable colors."
  def swatch(nil), do: "transparent"

  def swatch(color) do
    case String.downcase(color) do
      "grey" -> "#9ca3af"
      "gray" -> "#9ca3af"
      c -> c
    end
  end
end
