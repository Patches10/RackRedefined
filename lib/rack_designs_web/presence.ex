defmodule RackDesignsWeb.Presence do
  @moduledoc "Tracks who is looking at which project and tab."
  use Phoenix.Presence, otp_app: :rack_designs, pubsub_server: RackDesigns.PubSub
end
