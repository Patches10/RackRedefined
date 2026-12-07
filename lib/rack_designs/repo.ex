defmodule RackDesigns.Repo do
  use Ecto.Repo,
    otp_app: :rack_designs,
    adapter: Ecto.Adapters.Postgres
end
