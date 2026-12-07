defmodule RackDesigns.Catalog do
  @moduledoc "The parts catalog shared by every project."
  import Ecto.Query
  alias RackDesigns.Repo
  alias RackDesigns.Catalog.Part

  def list_parts(opts \\ []) do
    Part
    |> maybe_search(opts[:search])
    |> maybe_category(opts[:category])
    |> maybe_rackable(opts[:rackable])
    |> order_by([p], [p.category, p.manufacturer, p.model])
    |> Repo.all()
  end

  defp maybe_search(q, nil), do: q
  defp maybe_search(q, ""), do: q

  defp maybe_search(q, term) do
    like = "%#{String.replace(term, ~w(% _), "")}%"

    where(
      q,
      [p],
      ilike(p.part_number, ^like) or ilike(p.model, ^like) or ilike(p.manufacturer, ^like) or
        ilike(p.description, ^like)
    )
  end

  defp maybe_category(q, nil), do: q
  defp maybe_category(q, ""), do: q
  defp maybe_category(q, c), do: where(q, [p], p.category == ^c)

  defp maybe_rackable(q, true), do: where(q, [p], p.category not in ["cable", "accessory"])
  defp maybe_rackable(q, _), do: q

  def get_part!(id), do: Repo.get!(Part, id)

  def create_part(attrs) do
    %Part{} |> Part.changeset(attrs) |> Repo.insert() |> notify()
  end

  def update_part(%Part{} = part, attrs) do
    part |> Part.changeset(attrs) |> Repo.update() |> notify()
  end

  def delete_part(%Part{} = part) do
    part
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.foreign_key_constraint(:id,
      name: "devices_part_id_fkey",
      message: "is used in a rack design"
    )
    |> Ecto.Changeset.foreign_key_constraint(:id,
      name: "bom_items_part_id_fkey",
      message: "is used on a BOM"
    )
    |> Repo.delete()
    |> notify()
  end

  def change_part(%Part{} = part, attrs \\ %{}), do: Part.changeset(part, attrs)

  def subscribe, do: Phoenix.PubSub.subscribe(RackDesigns.PubSub, "catalog")

  defp notify({:ok, part} = ok) do
    Phoenix.PubSub.broadcast(RackDesigns.PubSub, "catalog", {:catalog_changed, part.id})
    ok
  end

  defp notify(other), do: other
end
