defmodule Depwatch.Report do
  @moduledoc "Turns results into Markdown or JSON."

  @outdated [:major, :minor, :patch]

  def outdated?(dependency), do: dependency.status in @outdated

  @doc "`results` is a list of `{project_path, dependencies}`."
  def render(results, :json) do
    projects =
      for {path, dependencies} <- results do
        %{project: path, dependencies: Enum.map(dependencies, &Map.from_struct/1)}
      end

    JSON.encode!(%{checked_at: timestamp(), projects: projects}) <> "\n"
  end

  def render(results, :markdown) do
    ["# Dependency report\n\nChecked at #{timestamp()}\n" | Enum.map(results, &project/1)]
    |> IO.iodata_to_binary()
  end

  defp project({path, []}), do: "\n## #{path}\n\nNo dependencies found.\n"

  defp project({path, dependencies}) do
    count = Enum.count(dependencies, &outdated?/1)

    rows =
      for d <- Enum.sort_by(dependencies, &{not outdated?(&1), &1.manifest, &1.name}) do
        "| #{d.name} | #{d.current || "?"} | #{d.latest || "?"} | #{label(d)} | #{d.manifest} |\n"
      end

    [
      "\n## #{path}\n\n#{count} of #{length(dependencies)} outdated.\n\n",
      "| Dependency | Current | Latest | Status | Declared in |\n|---|---|---|---|---|\n",
      rows
    ]
  end

  defp label(%{status: :current}), do: "up to date"
  defp label(%{status: :error, error: reason}), do: "check failed: #{reason}"
  defp label(%{status: :unknown}), do: "cannot compare"
  defp label(%{status: level}), do: "#{level} update"

  defp timestamp, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
