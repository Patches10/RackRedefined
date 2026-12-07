defmodule RackDesigns.Storage do
  @moduledoc """
  Where uploaded build images live. Local disk for now (`:uploads_dir`
  config, default `priv/uploads`); swap for S3/Azure Blob later by changing
  this module only.
  """

  def dir do
    Application.get_env(:rack_designs, :uploads_dir) ||
      Path.join(:code.priv_dir(:rack_designs) |> to_string(), "uploads")
  end

  @doc "Copies a temp file into storage and returns its stored name."
  def store(tmp_path, original_name) do
    File.mkdir_p!(dir())
    ext = original_name |> Path.extname() |> String.downcase()

    name =
      "#{System.unique_integer([:positive])}-#{:crypto.strong_rand_bytes(6) |> Base.url_encode64(padding: false)}#{ext}"

    File.cp!(tmp_path, Path.join(dir(), name))
    name
  end

  @doc "Absolute path for a stored name, or nil if the name is unsafe."
  def path(name) do
    if name =~ ~r/^[A-Za-z0-9_\-]+\.[a-z0-9]+$/, do: Path.join(dir(), name), else: nil
  end

  def url(nil), do: nil
  def url(name), do: "/uploads/#{name}"
end
