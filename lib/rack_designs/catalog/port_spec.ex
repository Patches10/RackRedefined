defmodule RackDesigns.Catalog.PortSpec do
  @moduledoc """
  Parses compact port descriptions into a list of ports.

  Each comma-separated entry is `name:kind:media`, where `kind` is one of
  `data`, `mgmt` or `power` (default `data`) and `media` is free text
  (RJ45, SFP28, QSFP28, C13, C14, C19, C20, ...).

  A trailing numeric range in the name expands into several ports:

      iex> {:ok, ports} = parse("Eth1/1-3:data:SFP28")
      iex> Enum.map(ports, & &1.name)
      ["Eth1/1", "Eth1/2", "Eth1/3"]
  """

  @kinds ~w(data mgmt power)

  defmodule Port do
    @moduledoc false
    defstruct [:name, :kind, :media]
  end

  def kinds, do: @kinds

  @doc "Parses a spec string. `nil` and blank strings give an empty list."
  def parse(nil), do: {:ok, []}

  def parse(spec) when is_binary(spec) do
    spec
    |> String.split([",", "\n"], trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.reduce_while({:ok, []}, fn entry, {:ok, acc} ->
      case parse_entry(entry) do
        {:ok, ports} -> {:cont, {:ok, acc ++ ports}}
        {:error, _} = err -> {:halt, err}
      end
    end)
    |> check_duplicates()
  end

  @doc "Like `parse/1` but returns `[]` on invalid specs."
  def ports(spec) do
    case parse(spec) do
      {:ok, ports} -> ports
      _ -> []
    end
  end

  defp parse_entry(entry) do
    {name, kind, media} =
      case String.split(entry, ":") |> Enum.map(&String.trim/1) do
        [name] -> {name, "data", nil}
        [name, kind] -> {name, kind, nil}
        [name, kind, media | _] -> {name, kind, media}
      end

    kind = String.downcase(kind)

    cond do
      name == "" ->
        {:error, "port entry \"#{entry}\" has no name"}

      kind not in @kinds ->
        {:error, "port kind \"#{kind}\" must be one of #{Enum.join(@kinds, ", ")}"}

      true ->
        {:ok, Enum.map(expand(name), &%Port{name: &1, kind: kind, media: blank_nil(media)})}
    end
  end

  # "Eth1/1-48" -> Eth1/1 .. Eth1/48, "PSU1-2" -> PSU1, PSU2
  defp expand(name) do
    case Regex.run(~r/^(.*?)(\d+)-(\d+)$/, name) do
      [_, prefix, from, to] ->
        {a, b} = {String.to_integer(from), String.to_integer(to)}
        if b >= a and b - a < 1024, do: Enum.map(a..b, &"#{prefix}#{&1}"), else: [name]

      _ ->
        [name]
    end
  end

  defp check_duplicates({:ok, ports}) do
    dupes = ports |> Enum.frequencies_by(& &1.name) |> Enum.filter(fn {_, n} -> n > 1 end)

    case dupes do
      [] -> {:ok, ports}
      [{name, _} | _] -> {:error, "port \"#{name}\" is listed more than once"}
    end
  end

  defp check_duplicates(err), do: err

  defp blank_nil(""), do: nil
  defp blank_nil(v), do: v
end
