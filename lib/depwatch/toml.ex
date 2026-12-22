defmodule Depwatch.Toml do
  @moduledoc "The little of TOML that lockfiles and `Cargo.toml` need."

  @doc "`%{name => version}` from the `[[package]]` blocks of a lockfile."
  def lock(path) do
    case File.read(path) do
      {:ok, source} ->
        for block <- String.split(source, "[[package]]"),
            [_, name] <- [Regex.run(~r/^name = "([^"]+)"/m, block)],
            [_, version] <- [Regex.run(~r/^version = "([^"]+)"/m, block)],
            into: %{},
            do: {name, version}

      {:error, _} ->
        %{}
    end
  end

  @doc "The text of `key = \"text\"` in a section of `entries/1`, or `nil`."
  def string(entries, section, key) do
    with {_, _, value} <- Enum.find(entries, &match?({^section, ^key, _}, &1)),
         [_, text] <- Regex.run(~r/^["']([^"']*)["']/, value) do
      text
    else
      _ -> nil
    end
  end

  @doc "`[{section, key, value}]` for every `key = value` line."
  def entries(source) do
    source
    |> String.split("\n")
    |> Enum.reduce({"", []}, fn line, {section, found} ->
      line = String.trim(line)

      cond do
        match = Regex.run(~r/^\[+([^\]]+)\]+/, line) ->
          {Enum.at(match, 1), found}

        match = Regex.run(~r/^([\w-]+)\s*=\s*(.+)$/, line) ->
          [_, key, value] = match
          {section, [{section, key, value} | found]}

        true ->
          {section, found}
      end
    end)
    |> elem(1)
    |> Enum.reverse()
  end
end
