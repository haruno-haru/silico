defmodule Silico.MixProject do
  use Mix.Project

  def project do
    [
      app: :silico,
      version: "0.1.0",
      elixir: "~> 1.15",
      start_permanent: Mix.env() == :prod,
      erlc_paths: ["src"],
      elixirc_paths: ["lib"],
      deps: deps(),
      name: "Silico",
      description:
        "Unified read-only CPU, GPU, and NPU hardware topology and capabilities introspection for Erlang, Elixir, and Gleam.",
      package: package(),
      docs: docs()
    ]
  end

  def application do
    [
      extra_applications: []
    ]
  end

  defp deps do
    [
      {:silico_cpu, "~> 0.1.2"},
      {:silico_gpu, "~> 0.1.1"},
      {:silico_npu, "~> 0.1.1"},
      {:jason, "~> 1.4", optional: true},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      name: "silico",
      licenses: ["Apache-2.0"],
      build_tools: ["mix", "rebar3", "gleam"],
      links: %{
        "GitHub" => "https://github.com/haruno-haru/silico"
      },
      files: ~w(
        lib
        src
        mix.exs
        rebar.config
        gleam.toml
        README.md
        LICENSE
        CHANGELOG.md
      )
    ]
  end

  defp docs do
    [
      main: "readme",
      source_url: "https://github.com/haruno-haru/silico",
      source_ref: "v0.1.0",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"]
    ]
  end
end
