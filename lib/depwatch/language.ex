defmodule Depwatch.Language do
  @moduledoc """
  The version of a language that a project uses, such as Elixir 1.18.1.

  `basis` says where the version comes from:

    * `:exact` - a file of the project, or of a folder above it, names it
    * `:installed` - nothing names it, so this is the one installed on this machine
    * `:minimum` - the oldest version the project allows; nothing better is known
  """

  # latest_supported is the newest fix for the version line in use, such as 1.18.6 for 1.18.
  defstruct [
    :name,
    :current,
    :basis,
    :manifest,
    :latest,
    :latest_supported,
    :supported,
    :support_ends,
    :status,
    :error,
    commands: []
  ]

  @timeout 10_000

  @doc """
  Finds the version of a language that the project in `dir` names, by only reading files.

  `name` is the language's name on endoflife.date. Options:

    * `:files` - version files, such as `.nvmrc`: `name` or `{name, function}`, where the
      function takes the file's text and returns the version text or `nil`
    * `:tools` - the language's names in `.tool-versions` (default: `[name]`)
    * `:minimum` - `{file, requirement}`, such as `{"mix.exs", "~> 1.18"}`
    * `:commands` - `{program, arguments}` that print the installed version; the first
      program that is installed is used
  """
  def find(dir, name, options \\ []) do
    files = Enum.map(options[:files] || [], &reader/1)
    tools = options[:tools] || [name]
    readers = files ++ [{".tool-versions", &tool_version(&1, tools)}]
    language = %__MODULE__{name: name, commands: options[:commands] || []}

    case named(Path.expand(dir), readers) do
      {path, version} ->
        %{language | current: version, basis: :exact, manifest: path}

      nil ->
        {file, requirement} = options[:minimum] || {nil, nil}
        version = lowest(requirement)
        if version, do: minimum(language, version, Path.join(dir, file)), else: language
    end
  end

  defp minimum(language, version, path),
    do: %{language | current: version, basis: :minimum, manifest: path}

  defp reader({file, function}), do: {file, function}
  defp reader(file), do: {file, &first_line/1}

  # The nearest folder that names the language decides, going up from the project. The home
  # folder is left out: a version there is this machine's default, not the project's. A name
  # without a number, such as `lts/*` or `system`, does not say which version it is.
  defp named(dir, readers) do
    found =
      Enum.find_value(readers, fn {file, read} ->
        path = Path.join(dir, file)

        with {:ok, source} <- File.read(path),
             text when is_binary(text) <- read.(source) do
          {path, clean(text)}
        else
          _ -> nil
        end
      end)

    parent = Path.dirname(dir)

    case found do
      {_path, nil} -> nil
      nil when parent != dir -> if parent != System.user_home(), do: named(parent, readers)
      found -> found
    end
  end

  defp first_line(source) do
    source
    |> lines()
    |> List.first()
  end

  defp tool_version(source, tools) do
    Enum.find_value(lines(source), fn line ->
      case String.split(line) do
        [tool, version | _] -> if tool in tools, do: version
        _ -> nil
      end
    end)
  end

  defp lines(source) do
    for line <- String.split(source, ["\r\n", "\n"]),
        line = line |> String.replace(~r/#.*/, "") |> String.trim(),
        line != "",
        do: line
  end

  # "v20.1.0", "go1.22.5" and "1.20.5-otp-29" without what is not the version.
  defp clean(text) do
    case Regex.run(~r/^(?:v|go)?(\d[\w.+-]*)$/, text) do
      [_, version] -> String.replace(version, ~r/-otp-\d+$/, "")
      nil -> nil
    end
  end

  # The version after the first `>=`, `~>`, `^` or the like, or at the start.
  defp lowest(requirement) when is_binary(requirement) do
    number = "v?(\\d+(?:\\.\\d+)*)"

    with nil <- Regex.run(~r/(?:>=|~>|~=|==|\^|~|=)\s*#{number}/, requirement),
         nil <- Regex.run(~r/^\s*#{number}/, requirement) do
      nil
    else
      [_, version] -> version
    end
  end

  defp lowest(_), do: nil

  @doc """
  The version installed on this machine, or `nil`.

  The program runs in the root folder, never in the project: version managers read the
  current folder, so a project could otherwise choose what is run or downloaded.
  """
  def installed(commands) do
    with {program, arguments} <- Enum.find(commands, &System.find_executable(elem(&1, 0))),
         {output, 0} <- run(System.find_executable(program), arguments),
         [version] <- Regex.run(~r/\d+(?:\.\d+)+/, output) do
      version
    else
      _ -> nil
    end
  end

  defp run(program, arguments) do
    task =
      Task.async(fn ->
        try do
          System.cmd(program, arguments, cd: "/", stderr_to_stdout: true)
        rescue
          _ -> nil
        end
      end)

    case Task.yield(task, @timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      _ -> nil
    end
  end
end
