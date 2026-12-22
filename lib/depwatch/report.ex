defmodule Depwatch.Report do
  @moduledoc "Turns results into Markdown or JSON."

  @outdated [:major, :minor, :patch]

  def outdated?(dependency), do: dependency.status in @outdated

  @doc "`results` is a list of `{project_path, languages, dependencies}`."
  def render(results, :json) do
    projects =
      for {path, languages, dependencies} <- results do
        %{
          project: path,
          languages: Enum.map(languages, &(&1 |> Map.from_struct() |> Map.delete(:commands))),
          dependencies: Enum.map(dependencies, &Map.from_struct/1)
        }
      end

    JSON.encode!(%{checked_at: timestamp(), projects: projects}) <> "\n"
  end

  def render(results, :markdown) do
    ["# Dependency report\n\nChecked at #{timestamp()}\n" | Enum.map(results, &project/1)]
    |> IO.iodata_to_binary()
  end

  defp project({path, languages, dependencies}),
    do: ["\n## #{path}\n", languages(languages), dependencies(dependencies)]

  defp languages([]), do: ""

  defp languages(languages) do
    rows =
      for l <- languages do
        "| #{l.name} | #{l.current} | #{l.latest || "?"} | #{language_label(l)} | " <>
          "#{l.manifest || "installed here"} |\n"
      end

    ["\n| Language | Current | Latest | Status | Found in |\n|---|---|---|---|---|\n", rows]
  end

  defp dependencies([]), do: "\nNo dependencies found.\n"

  defp dependencies(dependencies) do
    count = Enum.count(dependencies, &outdated?/1)

    rows =
      for d <- Enum.sort_by(dependencies, &{not outdated?(&1), &1.manifest, &1.name}) do
        "| #{d.name} | #{d.current || "?"} | #{d.latest || "?"} | #{label(d)} | #{d.manifest} |\n"
      end

    [
      "\n#{count} of #{length(dependencies)} dependencies outdated.\n\n",
      "| Dependency | Current | Latest | Status | Declared in |\n|---|---|---|---|---|\n",
      rows
    ]
  end

  # Being older than the latest version is no fault of a minimum.
  defp language_label(%{status: :error} = language), do: label(language)
  defp language_label(%{basis: :minimum} = l), do: "minimum version" <> support(l)
  defp language_label(language), do: label(language) <> support(language)

  defp support(%{supported: false, support_ends: nil}), do: ", no longer supported"
  defp support(%{supported: false, support_ends: day}), do: ", no longer supported since #{day}"
  defp support(%{supported: true, support_ends: nil}), do: ", supported"
  defp support(%{supported: true, support_ends: day}), do: ", supported until #{day}"
  defp support(_), do: ""

  defp label(%{status: :current}), do: "up to date"
  defp label(%{status: :error, error: reason}), do: "check failed: #{reason}"
  defp label(%{status: :unknown}), do: "cannot compare"
  defp label(%{status: level}), do: "#{level} update"

  defp timestamp, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
