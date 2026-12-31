defmodule OnePassword.LiveEnvironmentsTest do
  # Needs OP_SERVICE_ACCOUNT_TOKEN for an account that may create Environments.
  # Creates one Environment, then deletes it. It touches nothing else.
  use ExUnit.Case, async: true
  @moduletag :live_environments

  alias OnePassword.{Environment, Environments}
  alias OnePassword.Environment.Secret

  test "creates, changes and deletes an Environment and its secrets" do
    token = fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end
    client = start_supervised!({OnePassword, auth: {:service_account, token}})
    name = "ex-sdk-test-#{System.os_time(:second)}"

    {:ok, %Environment{id: id, name: ^name}} = Environments.create(client, name)

    try do
      {:ok, environments} = Environments.list(client)
      assert id in Enum.map(environments, & &1.id)
      assert {:ok, %{id: ^id}} = Environments.get(client, name)

      new_name = name <> "-2"
      assert {:ok, %{id: ^id, name: ^new_name}} = Environments.rename(client, id, new_name)

      assert {:ok, %Secret{name: "API_KEY", concealed: true}} =
               Environments.create_secret(client, id, name: "API_KEY", value: "first")

      assert {:ok, %Secret{value: "first"}} =
               Environments.get_secret(client, id, "API_KEY", reveal: true)

      {:ok, held_back} = Environments.get_secret(client, id, "API_KEY")
      IO.puts("  held back value: #{inspect(held_back.value)}")
      refute held_back.value == "first"

      assert {:ok, %Secret{}} =
               Environments.update_secret(client, id, "API_KEY", value: "second")

      assert {:ok, [%Secret{name: "API_KEY", value: "second"}]} =
               Environments.list_secrets(client, id, reveal: true)

      assert :ok = Environments.delete_secret(client, id, "API_KEY")
      assert {:ok, []} = Environments.list_secrets(client, id)
    after
      assert :ok = Environments.delete(client, id)
    end
  end
end
