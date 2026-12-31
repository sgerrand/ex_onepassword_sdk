defmodule OnePassword.LiveTest do
  # Needs OP_SERVICE_ACCOUNT_TOKEN and OP_TEST_SECRET_REF. Only reads.
  # Asserts on booleans so that a failure never prints a secret.
  use ExUnit.Case, async: true
  @moduletag :live

  alias OnePassword.{Error, Item, Items, Secrets, Vaults}

  setup_all do
    timed("load core", fn -> {:ok, _} = OnePassword.Core.Wasm.new() end)
    token = fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end
    opts = [auth: {:service_account, token}]
    client = timed("sign in", fn -> start_supervised!({OnePassword, opts}) end)
    %{client: client, reference: System.fetch_env!("OP_TEST_SECRET_REF")}
  end

  defp timed(label, fun) do
    {time, result} = :timer.tc(fun, :millisecond)
    IO.puts("  #{label}: #{time} ms")
    result
  end

  test "resolves a secret", %{client: client, reference: reference} do
    secret = timed("resolve", fn -> Secrets.resolve!(client, reference) end)
    assert byte_size(secret) > 0

    assert {:ok, %{^reference => {:ok, resolved}}} =
             timed("resolve_all", fn -> Secrets.resolve_all(client, [reference]) end)

    same? = resolved.secret == secret
    assert same?
  end

  test "reports a missing vault", %{client: client} do
    reference = "op://no-such-vault-ex-sdk/item/field"
    assert {:error, %Error{}} = Secrets.resolve(client, reference)

    assert {:ok, %{^reference => {:error, %Error{type: :vault_not_found}}}} =
             Secrets.resolve_all(client, [reference])
  end

  test "reads the vault and item behind the reference", %{client: client, reference: reference} do
    {:ok, %{^reference => {:ok, %{vault_id: vault_id, item_id: item_id}}}} =
      Secrets.resolve_all(client, [reference])

    {:ok, vaults} = timed("list vaults", fn -> Vaults.list(client) end)
    assert vault_id in Enum.map(vaults, & &1.id)
    assert {:ok, %{id: ^vault_id}} = Vaults.get(client, vault_id)
    assert {:ok, %{id: ^vault_id}} = Vaults.get_overview(client, vault_id)

    {:ok, items} = timed("list items", fn -> Items.list(client, vault_id) end)
    assert item_id in Enum.map(items, & &1.id)

    {:ok, item} = timed("get item", fn -> Items.get(client, vault_id, item_id) end)
    assert %Item{id: ^item_id} = item
    assert {:ok, [{:ok, %Item{id: ^item_id}}]} = Items.get_all(client, vault_id, [item_id])
  end
end
