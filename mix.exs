defmodule Depwatch.MixProject do
  use Mix.Project

  def project do
    [
      app: :depwatch,
      version: "0.1.0",
      elixir: "~> 1.18",
      escript: [main_module: Depwatch.CLI],
      deps: []
    ]
  end

  def application, do: [extra_applications: [:logger, :inets, :ssl, :public_key]]
end
