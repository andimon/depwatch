defmodule Depwatch.Ecosystem.Go do
  @moduledoc "Reads the direct requirements of `go.mod`."
  alias Depwatch.Dependency

  def manifest, do: "go.mod"

  def dependencies(dir) do
    source = dir |> Path.join(manifest()) |> File.read!()

    # A module path has a dot in its first element, which tells it from `go 1.22` and the like.
    pattern = ~r/^(?:require\s+|\s+)([\w-]+\.[\w.-]+\/\S+|[\w-]+\.[a-z]+)\s+(v\S+)(.*)$/m

    for [_, name, version, rest] <- Regex.scan(pattern, source),
        not String.contains?(rest, "// indirect") do
      %Dependency{name: name, source: :go, current: version, manifest: manifest()}
    end
  end
end
