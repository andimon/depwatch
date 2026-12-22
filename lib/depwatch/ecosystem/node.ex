defmodule Depwatch.Ecosystem.Node do
  @moduledoc "Reads `package.json`, with exact versions from `package-lock.json`."
  @behaviour Depwatch.Ecosystem

  alias Depwatch.{Dependency, Language}

  @impl true
  def manifest, do: "package.json"

  @impl true
  def dependencies(dir) do
    package = dir |> Path.join(manifest()) |> File.read!() |> JSON.decode!()
    lock = read_lock(Path.join(dir, "package-lock.json"))

    for section <- ["dependencies", "devDependencies"],
        {name, spec} <- Map.get(package, section, %{}),
        # Skips file:, git, workspace: and alias specs, which the registry cannot answer for.
        not String.contains?(spec, [":", "/"]) do
      %Dependency{
        name: name,
        source: :npm,
        current: lock[name] || base(spec),
        manifest: manifest()
      }
    end
  end

  @impl true
  def languages(dir) do
    package = dir |> Path.join(manifest()) |> File.read!() |> JSON.decode!()

    [
      Language.find(dir, "nodejs",
        files: [".nvmrc", ".node-version"],
        tools: ["nodejs", "node"],
        minimum: {manifest(), package["engines"]["node"]},
        commands: [{"node", ["--version"]}]
      )
    ]
  end

  defp read_lock(path) do
    case File.read(path) do
      {:ok, source} ->
        for {"node_modules/" <> name, %{"version" => version}} <-
              Map.get(JSON.decode!(source), "packages", %{}),
            into: %{},
            do: {name, version}

      {:error, _} ->
        %{}
    end
  end

  defp base(spec) do
    case Regex.run(~r/\d+(\.\d+)*(-[\w.]+)?/, spec) do
      [version | _] -> version
      nil -> nil
    end
  end
end
