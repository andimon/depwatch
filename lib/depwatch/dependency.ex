defmodule Depwatch.Dependency do
  @moduledoc "One direct dependency of a project."

  # source is the registry to ask: :hex, :npm, :pypi, :crates, :go or :github
  defstruct [:name, :source, :current, :latest, :manifest, :status, :error]
end
