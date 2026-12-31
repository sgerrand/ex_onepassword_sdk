defmodule OnePassword.VaultsTest do
  use ExUnit.Case, async: true

  alias OnePassword.{StubCore, Vault, Vaults}

  setup do
    %{client: start_supervised!({OnePassword, StubCore.client_opts()})}
  end

  test "list", %{client: client} do
    assert {:ok, [%Vault{id: "v1", type: :user_created, access: nil} = vault]} =
             Vaults.list(client)

    assert vault.created_at == ~U[2026-01-02 03:04:05Z]
  end

  test "get with access", %{client: client} do
    assert {:ok, %Vault{created_at: nil, access: [access]}} =
             Vaults.get(client, "v1", access: true)

    assert access == %{
             vault_id: "v1",
             accessor_type: :group,
             accessor_id: "g1",
             permissions: [:read_items, :create_items]
           }
  end

  test "permissions" do
    names = [:recover_vault, :read_items, :print_items]
    assert Vault.permissions_to_wire(names) == 1 + 32 + 8_388_608
    assert names |> Vault.permissions_to_wire() |> Vault.permissions_from_wire() == names
    assert Vault.permissions_to_wire([]) == 0
    assert_raise ArgumentError, fn -> Vault.permissions_to_wire([:fly]) end
  end
end
