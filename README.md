# OnePassword

An unofficial [1Password](https://1password.com) client for Elixir. It runs the
same core that 1Password uses in its own SDKs, so secrets are decrypted on your
machine.

This is early work. Today it can read secrets, manage items, files, vaults and
Environments, share items, look up groups, check secret references and make
passwords. You sign in with a
[service account](https://developer.1password.com/docs/service-accounts/).

1Password does not make or support this package.

## Install

Add it to your dependencies in `mix.exs`:

<!-- x-release-please-start-version -->

```elixir
def deps do
  [
    {:onepassword, "~> 0.1.3"}
  ]
end
```

<!-- x-release-please-end -->

You need Elixir 1.18 or later, on one of these systems:

| System | Processors |
|---|---|
| macOS | Apple silicon, Intel |
| Linux with glibc 2.31 or later, such as Debian 11 or Ubuntu 20.04 | ARM64, x86-64 |
| Alpine Linux | ARM64, x86-64 |

The package has a part written in Rust. Mix downloads a ready-made copy when it
compiles, and checks that it is the right file.

To build that part yourself, install [Rust](https://rustup.rs), add
`{:rustler, "~> 0.38.0"}` to your dependencies, and set `ONEPASSWORD_BUILD=1`
when you compile.

## Use

```elixir
{:ok, client} =
  OnePassword.start_link(
    auth: {:service_account, fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end},
    integration: {"my_app", "1.0.0"}
  )

{:ok, password} = OnePassword.Secrets.resolve(client, "op://vault/item/field")
```

The first use on a machine prepares the 1Password core. This takes about 1 second
on a fast laptop, and about 5 seconds on a server with one CPU. The result is
kept on disk, so later starts are quick. A new container starts without it, so
start the client when your app boots, not during a user's request. Allow about
400 MB of memory for a start without the kept result.

The result goes in the user's cache folder, such as `~/.cache/wasmtime` on Linux.
If that folder cannot be made, as on a read-only disk, the package still works,
but every start is slow.

Work with vaults and items:

```elixir
{:ok, vaults} = OnePassword.Vaults.list(client)
{:ok, items} = OnePassword.Items.list(client, vault_id)

{:ok, item} = OnePassword.Items.get(client, vault_id, item_id)
{:ok, item} = OnePassword.Items.update(client, %{item | title: "New title"})
```

Read a file in an item, or add one:

```elixir
{:ok, content} = OnePassword.Files.read(client, item, hd(item.files))

{:ok, item} =
  OnePassword.Files.attach(client, item,
    name: "ca.pem",
    content: File.read!("ca.pem"),
    section_id: "certificates",
    field_id: "ca"
  )
```

Share an item through a link:

```elixir
{:ok, link} =
  OnePassword.Shares.create(client, item,
    recipients: ["sam@example.com"],
    expires_after: :one_day
  )
```

A service account needs the "Share items" permission. Even with it, 1Password may
refuse with "you do not have the right permissions to perform this action: sharing
an item". [Others have seen this too](https://www.1password.community/developers-76/newly-created-service-accounts-get-403-on-item-share-older-service-account-with-the-same-permissions-still-works-26436).
Sharing did work from a vault that the service account made itself.

Read all the secrets in a
[1Password Environment](https://www.1password.dev/sdks/environments):

```elixir
{:ok, secrets} = OnePassword.Environments.list_secrets(client, "my-app", reveal: true)
```

These need no account:

```elixir
:ok = OnePassword.Secrets.validate_reference("op://vault/item/field")
{:ok, password} = OnePassword.Secrets.generate_password({:random, length: 32})
```

## Work on this package

You need [Rust](https://rustup.rs) and [Git LFS](https://git-lfs.com). The first
build takes about a minute.

Git LFS holds the 1Password core, which is a large file. If you cloned this repo
before you installed Git LFS, run:

```sh
git lfs install
git lfs pull
```

Then run the tests:

```sh
mix test
```

The Rust code has its own tests:

```sh
cd native/onepassword_nif && cargo test
```

The live tests read one secret from a real account. Use a service account that
can only read a test vault:

```sh
export OP_SERVICE_ACCOUNT_TOKEN=...
export OP_TEST_SECRET_REF=op://vault/item/field
mix test --only live
```

Two more live tests create items in a vault and then delete them. The second one
adds files to them. They need a service account that can write to that vault:

```sh
export OP_TEST_VAULT_ID=...
mix test --only live_write
mix test --only live_files
```

Another creates a 1Password Environment and then deletes it. It needs a service
account that can create Environments:

```sh
mix test --only live_environments
```

The sharing test creates an item with made-up values and a link to it, and then
deletes the item. The link is for an address that nobody can own, and lasts one
hour. The service account must be allowed to share items from the vault:

```sh
mix test --only live_shares
```

The vault test creates a vault, changes it, and then deletes it. It needs a
service account that can create vaults:

```sh
mix test --only live_vaults
```

The group test also creates and deletes a vault. It gives a group access to that
vault, and then takes the access away. It does not change the group. People in
the group may see the vault for a few seconds, so use a test group:

```sh
export OP_TEST_GROUP_ID=...
mix test --only live_groups
```

To make a release, see
[RELEASING.md](https://github.com/sgerrand/ex_onepassword_sdk/blob/main/RELEASING.md).

## Licence

BSD 2-Clause. See [LICENSE](LICENSE).

The package includes 1Password's SDK core, which 1Password publishes under the
[MIT licence](https://github.com/1Password/onepassword-sdk-go/blob/main/LICENSE).
