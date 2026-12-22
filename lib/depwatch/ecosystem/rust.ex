defmodule Depwatch.Ecosystem.Rust do
  @moduledoc "Reads `Cargo.toml`, with exact versions from `Cargo.lock`."
  @behaviour Depwatch.Ecosystem

  alias Depwatch.{Dependency, Language, Toml}

  @sections ~w(dependencies dev-dependencies build-dependencies workspace.dependencies)

  @impl true
  def manifest, do: "Cargo.toml"

  @impl true
  def dependencies(dir) do
    entries = dir |> Path.join(manifest()) |> File.read!() |> Toml.entries()
    lock = Toml.lock(Path.join(dir, "Cargo.lock"))

    # `name = "1.0"` or `name = { version = "1.0" }` in a dependency section.
    inline =
      for {section, name, value} <- entries,
          section in @sections,
          not String.contains?(value, ["path", "git =", "workspace"]),
          do: {name, version(value)}

    # `[dependencies.name]` followed by `version = "1.0"`.
    tables =
      for {section, "version", value} <- entries,
          [_, name] <- [Regex.run(~r/^(?:dev-|build-)?dependencies\.([\w-]+)$/, section)],
          do: {name, version(value)}

    for {name, declared} <- Enum.uniq_by(inline ++ tables, &elem(&1, 0)) do
      %Dependency{
        name: name,
        source: :crates,
        current: lock[name] || declared,
        manifest: manifest()
      }
    end
  end

  @impl true
  def languages(dir) do
    cargo = dir |> Path.join(manifest()) |> File.read!() |> Toml.entries()

    minimum =
      Toml.string(cargo, "package", "rust-version") ||
        Toml.string(cargo, "workspace.package", "rust-version")

    [
      Language.find(dir, "rust",
        files: [{"rust-toolchain.toml", &channel/1}],
        minimum: {manifest(), minimum},
        commands: [{"rustc", ["--version"]}]
      )
    ]
  end

  # `channel = "1.80.0"`. A name such as "stable" does not say which version it is.
  defp channel(source), do: source |> Toml.entries() |> Toml.string("toolchain", "channel")

  defp version(value) do
    case Regex.run(~r/(?:^|version\s*=\s*)"[^\d"]*(\d[\w.-]*)/, value) do
      [_, version] -> version
      nil -> nil
    end
  end
end
