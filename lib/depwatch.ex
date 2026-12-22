defmodule Depwatch do
  @moduledoc "Lists a project's direct dependencies and says which are outdated."
  alias Depwatch.{Ecosystem, Registry, Version}

  @ecosystems [Ecosystem.Elixir, Ecosystem.Node, Ecosystem.Python, Ecosystem.Rust, Ecosystem.Go]
  @skip ~w(deps _build node_modules target vendor .git .venv venv tmp)
  @depth 3

  @doc "Checks a project folder. `latest` looks up the newest version of a package."
  def check(path, latest \\ &Registry.latest/2) do
    path
    |> scan()
    |> Task.async_stream(&resolve(&1, latest), max_concurrency: 8, timeout: 60_000)
    |> Enum.map(fn {:ok, dependency} -> dependency end)
  end

  @doc "The direct dependencies of every manifest in the folder, without going online."
  def scan(path) do
    for dir <- directories(path, @depth),
        ecosystem <- @ecosystems,
        Enum.any?(List.wrap(ecosystem.manifest()), &File.regular?(Path.join(dir, &1))),
        dependency <- read(ecosystem, dir) do
      relative = dir |> Path.join(dependency.manifest) |> Path.relative_to(path)
      %{dependency | manifest: relative}
    end
  end

  # One broken manifest must not hide the others.
  defp read(ecosystem, dir) do
    ecosystem.dependencies(dir)
  rescue
    error ->
      IO.puts(:stderr, "depwatch: could not read #{dir}: #{Exception.message(error)}")
      []
  end

  defp directories(dir, depth) do
    children =
      with true <- depth > 0,
           {:ok, names} <- File.ls(dir) do
        for name <- Enum.sort(names),
            name not in @skip,
            child = Path.join(dir, name),
            match?({:ok, %{type: :directory}}, File.lstat(child)),
            found <- directories(child, depth - 1),
            do: found
      else
        _ -> []
      end

    [dir | children]
  end

  defp resolve(dependency, latest) do
    case latest.(dependency.source, dependency.name) do
      {:ok, version} ->
        status = Version.status(dependency.current, version)
        %{dependency | latest: version, status: status}

      {:error, reason} ->
        %{dependency | status: :error, error: reason}
    end
  end
end
