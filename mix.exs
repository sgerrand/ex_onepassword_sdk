defmodule OnePassword.MixProject do
  use Mix.Project

  @version "0.1.3"
  @source_url "https://github.com/sgerrand/ex_onepassword_sdk"

  def project do
    [
      app: :onepassword,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      name: "OnePassword",
      description: "An unofficial 1Password client that runs 1Password's own SDK core.",
      source_url: @source_url,
      package: package(),
      docs: docs()
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:rustler_precompiled, "~> 0.10.1"},
      # Only needed to build the Rust code yourself.
      {:rustler, "~> 0.38.0", optional: true, runtime: false},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      # MIT covers 1Password's core, in native/onepassword_nif/core.
      licenses: ["BSD-2-Clause", "MIT"],
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "#{@source_url}/blob/v#{@version}/CHANGELOG.md"
      },
      files: [
        "lib",
        "native/onepassword_nif/build.rs",
        "native/onepassword_nif/Cargo.lock",
        "native/onepassword_nif/Cargo.toml",
        "native/onepassword_nif/core",
        "native/onepassword_nif/src",
        "checksum-*.exs",
        "mix.exs",
        "CHANGELOG.md",
        "LICENSE",
        "README.md"
      ]
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"],
      groups_for_modules: [
        "Data types": [
          ~r/^OnePassword\.Item(\.|$)/,
          ~r/^OnePassword\.Environment(\.|$)/,
          OnePassword.Group,
          OnePassword.ItemOverview,
          OnePassword.ResolvedReference,
          OnePassword.SharePolicy,
          OnePassword.Vault
        ]
      ]
    ]
  end
end
