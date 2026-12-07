defmodule RackDesigns.Events do
  @moduledoc """
  Domain events for the outside world.

  Every change in a project ends up here as `emit/3`. Today it only logs and
  re-broadcasts on the `"events"` PubSub topic. When Signal, Salesforce or
  Jira integrations are added, they subscribe to that topic (or this module
  hands events to them), so the design code never calls an external system
  directly.
  """
  require Logger

  @topic "events"

  def topic, do: @topic

  def emit(section, project_id, actor) do
    event = %{
      type: "project.#{section}.changed",
      project_id: project_id,
      actor: actor,
      at: DateTime.utc_now()
    }

    Logger.debug("event #{event.type} project=#{project_id} actor=#{inspect(actor)}")
    Phoenix.PubSub.broadcast(RackDesigns.PubSub, @topic, {:event, event})
    :ok
  end
end
