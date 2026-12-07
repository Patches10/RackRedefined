defmodule RackDesigns.Integrations do
  @moduledoc """
  The seam where outside systems plug in later. Nothing here talks to a real
  system yet: each system has a behaviour and a `Noop` adapter, chosen in
  config:

      config :rack_designs, RackDesigns.Integrations,
        signal: RackDesigns.Integrations.Signal.Noop,
        salesforce: RackDesigns.Integrations.Salesforce.Noop,
        jira: RackDesigns.Integrations.Jira.Noop

  When an integration is built, write a module implementing the behaviour
  (for example `RackDesigns.Integrations.Signal.Http`) and point the config
  at it. Design code only calls the functions below.
  """

  def adapter(system) do
    :rack_designs
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(system, Module.concat([__MODULE__, Macro.camelize(to_string(system)), Noop]))
  end

  @doc """
  The design as one plain map: what an adapter would send to Signal
  (rack elevation, BOM, labels) or attach to a Jira issue.
  """
  def design_payload(project) do
    alias RackDesigns.{Reports, Projects}

    %{
      project:
        Map.take(project, [
          :id,
          :name,
          :customer,
          :site,
          :deal_number,
          :sales_order,
          :jira_key,
          :revision,
          :status
        ]),
      racks:
        Enum.map(project.racks, fn r ->
          %{
            name: r.name,
            height_u: r.height_u,
            devices:
              Enum.map(r.devices, fn d ->
                %{
                  part_number: d.part.part_number,
                  position_u: d.position_u,
                  face: d.face,
                  zero_u_side: d.zero_u_side,
                  hostname: d.hostname,
                  asset_tag: d.asset_tag
                }
              end)
          }
        end),
      bom: Reports.bom(project),
      cables:
        Enum.map(Reports.cable_plan(project), fn r ->
          Map.take(r.connection, [
            :designation,
            :kind,
            :a_port,
            :b_port,
            :media,
            :length_m,
            :color
          ])
          |> Map.merge(%{a_device: r.a_name, b_device: r.b_name})
        end),
      labels: Reports.labels(project),
      devices: length(Projects.all_devices(project))
    }
  end

  def push_design_to_signal(project), do: adapter(:signal).push_design(design_payload(project))
  def fetch_opportunity(deal_number), do: adapter(:salesforce).fetch_opportunity(deal_number)
  def link_jira_issue(project, key), do: adapter(:jira).link_issue(project.id, key)
end

defmodule RackDesigns.Integrations.Signal do
  @moduledoc "Signal (Foundry MES): receives released designs (BOM, elevation, labels)."
  @callback push_design(payload :: map()) :: {:ok, reference :: String.t()} | {:error, term()}
end

defmodule RackDesigns.Integrations.Salesforce do
  @moduledoc "Phoenix Salesforce: source of customer, site and deal details."
  @callback fetch_opportunity(deal_number :: String.t()) :: {:ok, map()} | {:error, term()}
end

defmodule RackDesigns.Integrations.Jira do
  @moduledoc "Jira: tracks engineering work and reviews for a design."
  @callback link_issue(project_id :: integer(), issue_key :: String.t()) :: :ok | {:error, term()}
end

defmodule RackDesigns.Integrations.Signal.Noop do
  @moduledoc false
  @behaviour RackDesigns.Integrations.Signal
  @impl true
  def push_design(_payload), do: {:error, :not_configured}
end

defmodule RackDesigns.Integrations.Salesforce.Noop do
  @moduledoc false
  @behaviour RackDesigns.Integrations.Salesforce
  @impl true
  def fetch_opportunity(_), do: {:error, :not_configured}
end

defmodule RackDesigns.Integrations.Jira.Noop do
  @moduledoc false
  @behaviour RackDesigns.Integrations.Jira
  @impl true
  def link_issue(_, _), do: {:error, :not_configured}
end
