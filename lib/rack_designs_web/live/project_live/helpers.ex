defmodule RackDesignsWeb.ProjectLive.Helpers do
  @moduledoc false

  def actor(socket), do: socket.assigns.current_user.name

  @doc "Reports a failed write as a flash on the parent page."
  def flash_error(%Ecto.Changeset{} = cs), do: send(self(), {:flash, :error, error_text(cs)})
  def flash_error(msg) when is_binary(msg), do: send(self(), {:flash, :error, msg})
  def flash_error(other), do: send(self(), {:flash, :error, inspect(other)})

  def flash_info(msg), do: send(self(), {:flash, :info, msg})

  def error_text(%Ecto.Changeset{} = cs) do
    cs
    |> Ecto.Changeset.traverse_errors(fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {k, v}, acc ->
        String.replace(acc, "%{#{k}}", to_string(inspect_val(v)))
      end)
    end)
    |> Enum.map_join("; ", fn {field, msgs} -> field_label(field) <> Enum.join(msgs, ", ") end)
  end

  # Position errors already read as full sentences ("U20-U21 overlaps ...").
  defp field_label(:position_u), do: ""
  defp field_label(:a_port), do: "A port: "
  defp field_label(:b_port), do: "B port: "
  defp field_label(field), do: Phoenix.Naming.humanize(field) <> " "

  defp inspect_val(v) when is_binary(v) or is_number(v) or is_atom(v), do: v
  defp inspect_val(v), do: inspect(v)

  def int(nil), do: nil
  def int(""), do: nil
  def int(v) when is_integer(v), do: v

  def int(v) when is_binary(v) do
    case Integer.parse(v) do
      {i, _} -> i
      :error -> nil
    end
  end
end
