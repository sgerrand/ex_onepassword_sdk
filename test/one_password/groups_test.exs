defmodule OnePassword.GroupsTest do
  use ExUnit.Case, async: true

  alias OnePassword.{Group, Groups, StubCore}

  setup do
    %{client: start_supervised!({OnePassword, StubCore.client_opts()})}
  end

  test "get", %{client: client} do
    assert {:ok, %Group{id: "g1", type: :user_defined, state: :active, vault_access: nil}} =
             Groups.get(client, "g1")
  end

  test "get with vault access", %{client: client} do
    assert {:ok, %Group{vault_access: [access]}} = Groups.get(client, "g1", vault_access: true)
    assert %{vault_id: "v1", accessor_type: :group, permissions: [:read_items]} = access
  end
end
