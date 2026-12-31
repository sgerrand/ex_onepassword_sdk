defmodule OnePassword.LiveWriteTest do
  # Needs OP_SERVICE_ACCOUNT_TOKEN and OP_TEST_VAULT_ID. Creates items in that
  # vault, then deletes the ones it created. It touches nothing else.
  use ExUnit.Case, async: true
  @moduletag :live_write

  alias OnePassword.{Item, Items}
  alias OnePassword.Item.{Field, Section, Website}

  test "creates, updates, archives and deletes items" do
    token = fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end
    vault_id = System.fetch_env!("OP_TEST_VAULT_ID")
    client = start_supervised!({OnePassword, auth: {:service_account, token}})
    title = "ex-sdk-test-#{System.unique_integer([:positive])}"

    {:ok, item} =
      Items.create(client, vault_id,
        category: :login,
        title: title,
        notes: "made by a test",
        tags: ["ex-sdk-test"],
        sections: [%Section{id: "extra", title: "Extra"}],
        websites: [%Website{url: "https://example.com", autofill: :never}],
        fields: [
          %Field{id: "username", title: "username", type: :text, value: "user"},
          %Field{id: "password", title: "password", type: :concealed, value: "first"},
          %Field{id: "colour", title: "colour", type: :text, value: "red", section_id: "extra"}
        ]
      )

    try do
      assert %Item{title: ^title, category: :login, notes: "made by a test"} = item
      assert [%Website{autofill: :never}] = item.websites

      fields =
        Enum.map(item.fields, fn
          %{id: "password"} = field -> %{field | value: "second"}
          field -> field
        end)

      {:ok, updated} = Items.update(client, %{item | title: title <> "-2", fields: fields})
      assert updated.title == title <> "-2"
      assert updated.version > item.version
      assert Enum.find(updated.fields, &(&1.id == "password")).value == "second"
      assert Enum.find(updated.fields, &(&1.id == "colour")).section_id == "extra"

      {:ok, [created]} =
        Items.create_all(client, vault_id, [[category: :secure_note, title: title <> "-3"]])

      assert {:ok, %Item{id: second_id}} = created
      assert {:ok, %{^second_id => :ok}} = Items.delete_all(client, vault_id, [second_id])

      assert :ok = Items.archive(client, vault_id, item.id)
      {:ok, archived} = Items.list(client, vault_id, state: :archived)
      assert item.id in Enum.map(archived, & &1.id)
    after
      assert :ok = Items.delete(client, vault_id, item.id)
    end
  end
end
