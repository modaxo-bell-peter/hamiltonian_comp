defmodule Tour.MixProject do
  use Mix.Project

  def project do
    [
      app: :tour,
      version: "0.1.0",
      elixir: "~> 1.18",
      escript: [main_module: Tour.CLI],
      deps: []
    ]
  end

  def application, do: [extra_applications: []]
end
