defmodule Depwatch.Version do
  @moduledoc "Loose version comparison that works across ecosystems."

  @doc "Returns `:current`, `:major`, `:minor`, `:patch` or `:unknown`."
  def status(current, latest) do
    with {cur, cur_final} <- parse(current), {new, new_final} <- parse(latest) do
      {cur, new} = pad(cur, new)

      cond do
        {new, new_final} <= {cur, cur_final} -> :current
        true -> level(cur, new)
      end
    else
      _ -> :unknown
    end
  end

  # The numbers, and 1 for a final release or 0 for a pre-release (which sorts before it).
  defp parse(version) when is_binary(version) do
    case Regex.run(~r/^[vV]?(\d+(?:\.\d+)*)(.*)$/, String.trim(version)) do
      [_, numbers, suffix] ->
        final = if Regex.match?(~r/^(-|\.?(a|b|rc|alpha|beta|dev)\d*)/, suffix), do: 0, else: 1
        {numbers |> String.split(".") |> Enum.map(&String.to_integer/1), final}

      nil ->
        nil
    end
  end

  defp parse(_), do: nil

  defp pad(a, b) do
    size = Enum.max([length(a), length(b), 3])
    {fill(a, size), fill(b, size)}
  end

  defp fill(list, size), do: list ++ List.duplicate(0, size - length(list))

  defp level([a | _], [b | _]) when a != b, do: :major
  defp level([_, a | _], [_, b | _]) when a != b, do: :minor
  defp level(_, _), do: :patch
end
