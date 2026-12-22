defmodule Depwatch.Ecosystem.Elixir do
  @moduledoc """
  Reads `mix.exs` and `mix.lock`. Both are parsed, never evaluated, so checking a
  project does not run its code.
  """
  @behaviour Depwatch.Ecosystem

  alias Depwatch.{Dependency, Language}

  @impl true
  def manifest, do: "mix.exs"

  @impl true
  def dependencies(dir) do
    lock = read_lock(Path.join(dir, "mix.lock"))

    dir
    |> Path.join(manifest())
    |> File.read!()
    |> parse!()
    |> declared()
    |> Enum.map(&dependency(&1, lock))
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq_by(& &1.name)
  end

  # The full version of Erlang/OTP is only in a file of its installation.
  @otp_version ~S"""
  {ok, V} = file:read_file(filename:join([code:root_dir(), "releases",
    erlang:system_info(otp_release), "OTP_VERSION"])), io:put_chars(V), halt().
  """

  @impl true
  def languages(dir) do
    requirement = dir |> Path.join(manifest()) |> File.read!() |> parse!() |> requirement()

    [
      Language.find(dir, "elixir",
        minimum: {manifest(), requirement},
        commands: [{"elixir", ["-e", "IO.puts(System.version())"]}]
      ),
      Language.find(dir, "erlang", commands: [{"erl", ["-noshell", "-eval", @otp_version]}])
    ]
  end

  # `elixir: "~> 1.18"` in `def project`.
  defp requirement(ast) do
    {_, found} =
      Macro.prewalk(ast, nil, fn
        {{:atom, "elixir"}, value} = node, nil when is_binary(value) -> {node, value}
        node, acc -> {node, acc}
      end)

    found
  end

  # Atoms stay as strings, so untrusted files cannot fill the atom table.
  defp parse!(source) do
    Code.string_to_quoted!(source,
      emit_warnings: false,
      static_atoms_encoder: fn name, _meta -> {:ok, {:atom, name}} end
    )
  end

  # The list in `def deps` / `defp deps`, plus a list given inline as `deps: [...]`.
  defp declared(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {{:atom, kind}, _, [{{:atom, "deps"}, _, _}, body]} = node, acc
        when kind in ["def", "defp"] ->
          {node, acc ++ entries(body)}

        {{:atom, "deps"}, list} = node, acc when is_list(list) ->
          {node, acc ++ entries(list)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  # Every `{:name, ...}` tuple, including ones behind `++` or a conditional.
  defp entries(ast) do
    {_, found} = Macro.prewalk(ast, [], &entry/2)
    Enum.reverse(found)
  end

  # A matched tuple is replaced with :dep, so its own options are not read as dependencies.
  defp entry({:{}, _, [{:atom, name}, requirement, opts]}, acc),
    do: {:dep, [{name, requirement, opts} | acc]}

  defp entry({{:atom, name}, requirement} = node, acc) when name not in ["do", "else"] do
    if dep?(requirement), do: {:dep, [{name, requirement, []} | acc]}, else: {node, acc}
  end

  defp entry(node, acc), do: {node, acc}

  defp dep?(value), do: is_binary(value) or (is_list(value) and Keyword.keyword?(value) == false)

  defp dependency({name, requirement, opts}, lock) do
    opts = options(if(is_list(requirement), do: requirement, else: opts))

    cond do
      opts["path"] || opts["in_umbrella"] ->
        nil

      repo = github_repo(opts) ->
        %Dependency{name: repo, source: :github, current: opts["tag"], manifest: manifest()}

      opts["git"] ->
        %Dependency{name: name, source: :git, current: opts["tag"], manifest: manifest()}

      true ->
        %Dependency{
          name: opts["hex"] || name,
          source: :hex,
          current: lock[name] || base(requirement),
          manifest: manifest()
        }
    end
  end

  defp options(list) do
    for {{:atom, key}, value} <- list, into: %{} do
      case value do
        {:atom, atom} -> {key, atom}
        other -> {key, other}
      end
    end
  end

  defp github_repo(%{"github" => repo}), do: repo

  defp github_repo(%{"git" => url}) when is_binary(url) do
    case Regex.run(~r{github\.com[:/]([^/]+/[^/]+?)(?:\.git)?/?$}, url) do
      [_, repo] -> repo
      nil -> nil
    end
  end

  defp github_repo(_), do: nil

  defp base(requirement) when is_binary(requirement) do
    case Regex.run(~r/\d+(\.\d+)*(-[\w.]+)?/, requirement) do
      [version | _] -> version
      nil -> nil
    end
  end

  defp base(_), do: nil

  # %{"name": {:hex, :name, "1.2.3", ...}}
  defp read_lock(path) do
    case File.read(path) do
      {:ok, source} ->
        {:%{}, _, pairs} = parse!(source)

        for {{:atom, name}, {:{}, _, [{:atom, "hex"}, _, version | _]}} <- pairs,
            into: %{},
            do: {name, version}

      {:error, _} ->
        %{}
    end
  end
end
