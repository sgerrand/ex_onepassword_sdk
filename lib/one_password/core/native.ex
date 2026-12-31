defmodule OnePassword.Core.Native do
  @moduledoc false
  # Loads the compiled Rust code. The Hex package has a checksum file. With it, we
  # download the library from GitHub and check it. A copy of the repo has no such
  # file, so we build from source. ONEPASSWORD_BUILD=1 always builds from source.

  version = Mix.Project.config()[:version]
  checksums = Path.expand("../../../checksum-#{__MODULE__}.exs", __DIR__)
  @external_resource checksums

  use RustlerPrecompiled,
    otp_app: :onepassword,
    crate: "onepassword_nif",
    version: version,
    base_url: "https://github.com/sgerrand/ex_onepassword_sdk/releases/download/v#{version}",
    force_build:
      System.get_env("ONEPASSWORD_BUILD") in ["1", "true"] or not File.exists?(checksums),
    nif_versions: ["2.15"],
    # Keep in step with .github/workflows/release.yml.
    targets: ~w(
      aarch64-apple-darwin
      aarch64-unknown-linux-gnu
      aarch64-unknown-linux-musl
      x86_64-apple-darwin
      x86_64-unknown-linux-gnu
      x86_64-unknown-linux-musl
    )

  def new, do: :erlang.nif_error(:nif_not_loaded)
  def call(_core, _function, _input), do: :erlang.nif_error(:nif_not_loaded)
end
