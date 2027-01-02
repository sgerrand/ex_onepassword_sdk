# Live tests need a real account. See the README for how to run them.
ExUnit.start(
  exclude: [
    :live,
    :live_write,
    :live_environments,
    :live_vaults,
    :live_groups,
    :live_files,
    :live_shares
  ]
)
