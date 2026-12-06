defmodule GoldPrice.MixProject do
  use Mix.Project

  def project do
    [
      app: :gold_price,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def cli do
    [preferred_envs: [format: :dev]]
  end

  def application do
    [
      extra_applications: [:logger],
      mod: {GoldPrice.Application, []}
    ]
  end

  defp deps do
    [
      {:duckdbex, "~> 0.7"},
      {:req, "~> 0.7"},
      {:jason, "~> 1.4"},
      {:plug, "~> 1.16"},
      {:bandit, "~> 1.0"},
      {:websockex, "~> 0.5"},
      {:quantum, "~> 3.5"},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end
end
