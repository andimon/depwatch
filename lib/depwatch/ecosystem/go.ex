defmodule Depwatch.Ecosystem.Go do
  @moduledoc "Reads the direct requirements of `go.mod`."
  @behaviour Depwatch.Ecosystem

  alias Depwatch.{Dependency, Language}

  @impl true
  def manifest, do: "go.mod"

  @impl true
  def dependencies(dir) do
    source = dir |> Path.join(manifest()) |> File.read!()

    # A module path has a dot in its first element, which tells it from `go 1.22` and the like.
    pattern = ~r/^(?:require\s+|\s+)([\w-]+\.[\w.-]+\/\S+|[\w-]+\.[a-z]+)\s+(v\S+)(.*)$/m

    for [_, name, version, rest] <- Regex.scan(pattern, source),
        not String.contains?(rest, "// indirect") do
      %Dependency{name: name, source: :go, current: version, manifest: manifest()}
    end
  end

  # `go 1.22` is the oldest version allowed, `toolchain go1.22.5` the one to use.
  @impl true
  def languages(dir) do
    source = dir |> Path.join(manifest()) |> File.read!()

    [
      Language.find(dir, "go",
        files: [{manifest(), &directive(&1, "toolchain")}],
        tools: ["go", "golang"],
        minimum: {manifest(), directive(source, "go")},
        commands: [{"go", ["version"]}]
      )
    ]
  end

  defp directive(source, name) do
    case Regex.run(~r/^#{name}\s+(\S+)/m, source) do
      [_, value] -> value
      nil -> nil
    end
  end
end
