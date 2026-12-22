defmodule Depwatch.CLI do
  @moduledoc "The `depwatch` command."
  alias Depwatch.{Interval, Report}

  @default_interval "1d"

  @usage """
  Usage:
    depwatch check [PATH ...]    check once
    depwatch watch [PATH ...]    check now, then again after every interval

  PATH is a project folder (default: the current one).

  Options:
    --interval, -i 1d    time between checks in watch mode: m, h or d (default: #{@default_interval}, at most 30d)
    --output, -o FILE    also write the report to FILE
    --format, -f FORMAT  markdown (default) or json
    --help, -h           show this help
  """

  def main(argv) do
    case parse(argv) do
      :help ->
        IO.puts(@usage)

      {:ok, :check, options} ->
        run(options)

      {:ok, :watch, options} ->
        watch(options)

      {:error, message} ->
        IO.puts(:stderr, "depwatch: #{message}\n\n#{@usage}")
        System.halt(1)
    end
  end

  def parse(argv) do
    {flags, args, invalid} =
      OptionParser.parse(argv,
        strict: [interval: :string, output: :string, format: :string, help: :boolean],
        aliases: [i: :interval, o: :output, f: :format, h: :help]
      )

    interval = Keyword.get(flags, :interval, @default_interval)
    format = Keyword.get(flags, :format, "markdown")

    cond do
      flags[:help] ->
        :help

      invalid != [] ->
        {:error, "invalid option #{invalid |> hd() |> elem(0)}"}

      format not in ["markdown", "json"] ->
        {:error, "unknown format #{format}"}

      Interval.parse(interval) == :error ->
        {:error, "invalid interval #{interval}"}

      true ->
        {:ok, milliseconds} = Interval.parse(interval)

        command(args, %{
          interval: milliseconds,
          output: flags[:output],
          format: if(format == "json", do: :json, else: :markdown)
        })
    end
  end

  defp command([command | paths], options) when command in ["check", "watch"] do
    paths = if paths == [], do: ["."], else: paths

    case Enum.reject(paths, &File.dir?/1) do
      [] ->
        paths = Enum.map(paths, &Path.expand/1)
        action = if command == "watch", do: :watch, else: :check
        {:ok, action, Map.put(options, :paths, paths)}

      [missing | _] ->
        {:error, "not a folder: #{missing}"}
    end
  end

  defp command(_, _), do: {:error, "expected check or watch"}

  defp watch(options) do
    # A failed run (disk full, unwritable output) must not end the job.
    try do
      run(options)
    rescue
      error -> IO.puts(:stderr, "depwatch: check failed: #{Exception.message(error)}")
    end

    Process.sleep(options.interval)
    watch(options)
  end

  defp run(%{paths: paths, format: format, output: output}) do
    report =
      paths
      |> Enum.map(&{&1, Depwatch.check_languages(&1), Depwatch.check(&1)})
      |> Report.render(format)

    IO.write(report)
    if output, do: File.write!(output, report)
  end
end
