defmodule Depwatch.Ecosystem do
  @moduledoc """
  What depwatch needs to know about a kind of project, such as Node.js.

  A module with this behaviour, listed in `Depwatch`, adds support for one. Project files
  are untrusted input: parse them, never evaluate them or turn their contents into atoms.
  """

  @doc "The file that marks such a project, or a list of files when any of them does."
  @callback manifest() :: String.t() | [String.t()]

  @doc "The direct dependencies of the project in a folder that has the manifest."
  @callback dependencies(dir :: Path.t()) :: [%Depwatch.Dependency{}]

  @doc "The languages the project is written in. See `Depwatch.Language.find/3`."
  @callback languages(dir :: Path.t()) :: [%Depwatch.Language{}]
end
