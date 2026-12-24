defmodule Jido.Chat.X.MixProject do
  use Mix.Project

  @version "1.0.1"
  # The last Jido Chat core commit before core absorbed this adapter. The core
  # ecosystem workflow tests this package against the same commit.
  @jido_chat_ref "c0e1cf36e3ae3ca205427f8aa992951458915425"
  @source_url "https://github.com/agentjido/jido_chat_x"
  @description "X/Twitter Direct Messages adapter package for Jido.Chat"

  def project do
    [
      app: :jido_chat_x,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      name: "Jido Chat X",
      description: @description,
      source_url: @source_url,
      homepage_url: @source_url,
      package: package(),
      docs: docs()
    ]
  end

  def application, do: [extra_applications: [:logger]]

  def cli,
    do: [preferred_envs: [quality: :test, q: :test, "test.contracts": :test]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:jido_chat, github: "agentjido/jido_chat", ref: @jido_chat_ref},
      {:xdk_elixir, "~> 1.0"},
      {:jason, "~> 1.4"},
      # The pinned core allows only MDEx 0.14, which has security advisories.
      {:mdex, "~> 0.15.0", override: true},
      {:dotenvy, "~> 1.2"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.40.4", only: :dev, runtime: false},
      {:git_ops, "~> 2.9", only: :dev, runtime: false},
      {:plumbline, "1.0.0-rc.1", only: plumbline_envs(), runtime: false}
    ]
  end

  # Plumbline requires Elixir 1.20. Keep the dependency in the lock on older versions.
  defp plumbline_envs do
    if Version.match?(System.version(), "~> 1.20"), do: [:dev, :test], else: []
  end

  defp aliases do
    [
      q: ["quality"],
      "test.contracts": ["test test/jido/chat/x/adapter_test.exs"],
      quality: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --strict",
        "test --cover"
      ]
    ]
  end

  defp package do
    [
      files: ["lib", "docs", "mix.exs", "README.md", "LICENSE", "CHANGELOG.md", "usage-rules.md"],
      maintainers: ["Mike Hostetler"],
      licenses: ["Apache-2.0"],
      links: %{
        "Changelog" => "https://github.com/agentjido/jido_chat_x/blob/main/CHANGELOG.md",
        "Discord" => "https://jido.run/discord",
        "Documentation" => "https://hexdocs.pm/jido_chat_x",
        "GitHub" => @source_url,
        "Website" => "https://jido.run"
      }
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: [
        "README.md",
        "usage-rules.md",
        "docs/v3-upgrade-validation.md"
      ],
      groups_for_modules: [
        Adapter: [Jido.Chat.X, Jido.Chat.X.Adapter],
        Transport: [Jido.Chat.X.Transport, Jido.Chat.X.Transport.XdkClient]
      ]
    ]
  end
end
