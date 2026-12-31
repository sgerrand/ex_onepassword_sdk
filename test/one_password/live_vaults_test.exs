defmodule OnePassword.LiveVaultsTest do
  # Needs OP_SERVICE_ACCOUNT_TOKEN for an account that may create vaults. The group
  # test also needs OP_TEST_GROUP_ID. Each test creates its own vault, then deletes
  # it. They touch no other vault, and do not change the group itself.
  use ExUnit.Case, async: true

  alias OnePassword.{Error, Group, Groups, Vault, Vaults}

  setup do
    token = fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end
    %{client: start_supervised!({OnePassword, auth: {:service_account, token}})}
  end

  defp with_vault(client, fun) do
    title = "ex-sdk-test-#{System.os_time(:millisecond)}-#{System.unique_integer([:positive])}"
    {:ok, vault} = Vaults.create(client, title: title, description: "made by a test")

    try do
      assert %Vault{title: ^title, description: "made by a test"} = vault
      fun.(vault)
    after
      assert :ok = Vaults.delete(client, vault.id)
    end

    vault
  end

  defp group_permissions(client, vault_id, group_id) do
    {:ok, %Vault{access: access}} = Vaults.get(client, vault_id, access: true)

    Enum.find_value(access, fn entry ->
      if entry.accessor_type == :group and entry.accessor_id == group_id, do: entry.permissions
    end)
  end

  @tag :live_vaults
  test "creates, changes and deletes a vault", %{client: client} do
    %Vault{id: id} =
      with_vault(client, fn %Vault{id: id, title: title} ->
        {:ok, vaults} = Vaults.list(client)
        assert id in Enum.map(vaults, & &1.id)

        new_title = title <> "-2"
        assert {:ok, %Vault{id: ^id}} = Vaults.update(client, id, title: new_title)

        # What the update leaves out stays the same.
        assert {:ok, %Vault{title: ^new_title, description: "made by a test"}} =
                 Vaults.get(client, id)

        assert {:ok, %Vault{}} = Vaults.update(client, id, description: "changed")

        assert {:ok, %Vault{title: ^new_title, description: "changed"} = overview} =
                 Vaults.get_overview(client, id)

        assert %DateTime{} = overview.created_at

        assert {:ok, %Vault{access: [_ | _]}} = Vaults.get(client, id, access: true)
      end)

    assert {:error, %Error{}} = Vaults.get(client, id)
  end

  @tag :live_groups
  test "gives a group access to a vault and takes it away", %{client: client} do
    group_id = System.fetch_env!("OP_TEST_GROUP_ID")

    assert {:ok, %Group{id: ^group_id, state: :active, vault_access: nil}} =
             Groups.get(client, group_id)

    with_vault(client, fn %Vault{id: id} ->
      assert group_permissions(client, id, group_id) == nil

      assert :ok = Vaults.grant_groups(client, id, %{group_id => [:read_items]})
      assert :read_items in group_permissions(client, id, group_id)
      refute :reveal_item_password in group_permissions(client, id, group_id)

      {:ok, group} = Groups.get(client, group_id, vault_access: true)
      assert id in Enum.map(group.vault_access, & &1.vault_id)

      permissions = [:read_items, :reveal_item_password]
      assert :ok = Vaults.update_groups(client, id, %{group_id => permissions})
      assert permissions -- group_permissions(client, id, group_id) == []

      assert :ok = Vaults.revoke_group(client, id, group_id)
      assert group_permissions(client, id, group_id) == nil
    end)
  end
end
