defmodule Depwatch.Ecosystem.Python do
  @moduledoc """
  Reads `requirements.txt`, or `pyproject.toml` with exact versions from `uv.lock`
  or `poetry.lock`.
  """
  @behaviour Depwatch.Ecosystem

  alias Depwatch.{Dependency, Language, Toml}

  @impl true
  def manifest, do: ["pyproject.toml", "requirements.txt"]

  @impl true
  def dependencies(dir) do
    lock =
      Map.merge(
        Toml.lock(Path.join(dir, "poetry.lock")),
        Toml.lock(Path.join(dir, "uv.lock"))
      )

    pyproject = read(dir, "pyproject.toml")

    specs =
      Enum.map(project_dependencies(pyproject), &{&1, "pyproject.toml"}) ++
        Enum.map(String.split(read(dir, "requirements.txt"), "\n"), &{&1, "requirements.txt"})

    specs
    |> Enum.map(fn {spec, file} -> dependency(spec, file, lock) end)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq_by(& &1.name)
  end

  @impl true
  def languages(dir) do
    pyproject = dir |> read("pyproject.toml") |> Toml.entries()

    [
      Language.find(dir, "python",
        files: [".python-version"],
        minimum: {"pyproject.toml", Toml.string(pyproject, "project", "requires-python")},
        commands: [{"python3", ["--version"]}, {"python", ["--version"]}]
      )
    ]
  end

  defp read(dir, file) do
    case File.read(Path.join(dir, file)) do
      {:ok, source} -> source
      {:error, _} -> ""
    end
  end

  # The `dependencies = [...]` array of `[project]`. Extras such as `pkg[x]` contain brackets,
  # so the array ends at a `]` on its own line or at the end of the line.
  defp project_dependencies(source) do
    with [_, array] <-
           Regex.run(~r/^\[project\]$.*?^dependencies\s*=\s*\[(.*?)\]\s*$/ms, source) do
      for [_, spec] <- Regex.scan(~r/["']([^"'\n]+)["']\s*(?:,|$)/m, array), do: spec
    else
      _ -> []
    end
  end

  defp dependency(spec, file, lock) do
    pattern = ~r/^\s*([A-Za-z0-9][\w.-]*)\s*(?:\[[^\]]*\])?\s*(?:(==|>=|~=)\s*([\w.]+))?/

    case Regex.run(pattern, spec) do
      [_, name | rest] ->
        name = name |> String.downcase() |> String.replace(~r/[._]+/, "-")
        declared = Enum.at(rest, 1)

        %Dependency{name: name, source: :pypi, current: lock[name] || declared, manifest: file}

      nil ->
        nil
    end
  end
end
