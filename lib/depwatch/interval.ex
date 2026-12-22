defmodule Depwatch.Interval do
  @moduledoc "Parses intervals such as `1d`, `12h` or `30m`."

  @units %{"m" => 60, "h" => 3600, "d" => 86_400}
  # The longest wait Process.sleep/1 accepts is about 49 days.
  @max_seconds 30 * 86_400

  @doc "Returns `{:ok, milliseconds}` or `:error`."
  def parse(text) do
    with [_, number, unit] <- Regex.run(~r/^(\d+)([mhd])$/, text),
         seconds = String.to_integer(number) * @units[unit],
         true <- seconds > 0 and seconds <= @max_seconds do
      {:ok, seconds * 1000}
    else
      _ -> :error
    end
  end
end
