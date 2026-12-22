defmodule Depwatch do
  @moduledoc "Lists a project's languages and direct dependencies, and says which are outdated."
  alias Depwatch.{Ecosystem, Language, Registry, Version}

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
    for {ecosystem, dir} <- projects(path),
        dependency <- read(ecosystem, dir) do
      relative = dir |> Path.join(dependency.manifest) |> Path.relative_to(path)
      %{dependency | manifest: relative}
    end
  end

  @doc """
  Checks the languages of a project folder. `releases` looks up a language's releases, and
  `installed` runs its commands to get the version on this machine.
  """
  def check_languages(
        path,
        releases \\ &Registry.releases/1,
        installed \\ &Language.installed/1
      ) do
    path
    |> scan_languages()
    |> Enum.group_by(& &1.name)
    |> Task.async_stream(
      fn {name, found} ->
        found |> fill_installed(installed) |> resolve_languages(releases.(name))
      end,
      timeout: 60_000
    )
    |> Enum.flat_map(fn {:ok, languages} -> languages end)
  end

  @doc "The languages that the files of a project folder name, without running anything."
  def scan_languages(path) do
    root = Path.expand(path)

    found =
      for {ecosystem, dir} <- projects(path), language <- read_languages(ecosystem, dir) do
        manifest = language.manifest && Path.relative_to(Path.expand(language.manifest), root)
        %{language | manifest: manifest}
      end

    Enum.uniq(found)
  end

  # scan/1 already tells about a manifest that cannot be read.
  defp read_languages(ecosystem, dir) do
    ecosystem.languages(dir)
  rescue
    _ -> []
  end

  # Without an exact version, the installed one says more than the minimum. It is asked once.
  defp fill_installed(languages, installed) do
    if Enum.all?(languages, &(&1.basis == :exact)) do
      languages
    else
      version = installed.(hd(languages).commands)

      languages
      |> Enum.map(fn
        %{basis: basis} = language when basis != :exact and version != nil ->
          %{language | current: version, basis: :installed, manifest: nil}

        language ->
          language
      end)
      |> Enum.uniq()
      |> Enum.reject(&is_nil(&1.current))
    end
  end

  defp resolve_languages(languages, {:ok, [newest | _] = releases}) do
    for language <- languages do
      release = Enum.find(releases, &in_line?(language.current, &1["name"]))

      %{
        language
        | latest: newest["latest"]["name"],
          status: language_status(language.current, release, newest),
          latest_supported: release["latest"]["name"],
          supported: release && not release["isEol"],
          support_ends: release["eolFrom"]
      }
    end
  end

  defp resolve_languages(languages, {:error, reason}),
    do: Enum.map(languages, &%{&1 | status: :error, error: reason})

  # A project that only says 1.20 uses any 1.20, so the lines are compared, not the fixes.
  defp language_status(line, %{"name" => line}, newest), do: Version.status(line, newest["name"])
  defp language_status(version, _, newest), do: Version.status(version, newest["latest"]["name"])

  # 1.18.1 belongs to the 1.18 line.
  defp in_line?(version, line), do: version == line or String.starts_with?(version, line <> ".")

  # Every folder with the manifest of an ecosystem.
  defp projects(path) do
    for dir <- directories(path, @depth),
        ecosystem <- @ecosystems,
        Enum.any?(List.wrap(ecosystem.manifest()), &File.regular?(Path.join(dir, &1))),
        do: {ecosystem, dir}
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
