# OnePassword

An unofficial [1Password](https://1password.com) client for Elixir. It runs the
same core that 1Password uses in its own SDKs, so secrets are decrypted on your
machine.

This is early work. Today it can read secrets, check secret references and make
passwords. You sign in with a
[service account](https://developer.1password.com/docs/service-accounts/).

## Install

The package is not on Hex yet. Use it from a local folder:

```elixir
def deps do
  [
    {:onepassword, path: "../ex_onepassword_sdk"}
  ]
end
```

You need Elixir 1.18 or later, [Rust](https://rustup.rs) and
[Git LFS](https://git-lfs.com). The first build takes about a minute.

Git LFS holds the 1Password core, which is a large file. If you cloned this repo
before you installed Git LFS, run:

```sh
git lfs install
git lfs pull
```

## Use

```elixir
{:ok, client} =
  OnePassword.start_link(
    auth: {:service_account, fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end},
    integration: {"my_app", "1.0.0"}
  )

{:ok, password} = OnePassword.Secrets.resolve(client, "op://vault/item/field")
```

These need no account:

```elixir
:ok = OnePassword.Secrets.validate_reference("op://vault/item/field")
{:ok, password} = OnePassword.Secrets.generate_password({:random, length: 32})
```

## Test

```sh
mix test
```

The live tests read one secret from a real account. Use a service account that
can only read a test vault:

```sh
export OP_SERVICE_ACCOUNT_TOKEN=...
export OP_TEST_SECRET_REF=op://vault/item/field
mix test --only live
```
