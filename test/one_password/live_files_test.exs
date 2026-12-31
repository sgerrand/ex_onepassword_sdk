defmodule OnePassword.LiveFilesTest do
  # Needs OP_SERVICE_ACCOUNT_TOKEN and OP_TEST_VAULT_ID. Creates two items in that
  # vault, then deletes them. It touches nothing else.
  # Compares content as booleans, so that a failure does not print whole files.
  use ExUnit.Case, async: true
  @moduletag :live_files

  alias OnePassword.{Files, Item, Items}
  alias OnePassword.Item.Section

  setup do
    token = fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end
    client = start_supervised!({OnePassword, auth: {:service_account, token}})
    %{client: client, vault_id: System.fetch_env!("OP_TEST_VAULT_ID")}
  end

  defp with_item(client, vault_id, attrs, fun) do
    title = "ex-sdk-test-#{System.os_time(:millisecond)}-#{System.unique_integer([:positive])}"
    {:ok, item} = Items.create(client, vault_id, [title: title] ++ attrs)

    try do
      fun.(item)
    after
      assert :ok = Items.delete(client, vault_id, item.id)
    end
  end

  defp assert_content(client, item, file, expected) do
    {time, {:ok, content}} = :timer.tc(fn -> Files.read(client, item, file) end, :millisecond)
    IO.puts("  read #{byte_size(expected)} bytes: #{time} ms")
    same? = content == expected
    assert same?
    assert file.size == byte_size(expected)
  end

  test "adds, reads and deletes files", %{client: client, vault_id: vault_id} do
    first = <<0, 255, 128, "first">>
    # Big enough to show a problem with size.
    second = :crypto.strong_rand_bytes(2_000_000)

    attrs = [
      category: :login,
      sections: [%Section{id: "extra", title: "Extra"}],
      files: [[name: "first.bin", content: first, section_id: "extra", field_id: "first"]]
    ]

    with_item(client, vault_id, attrs, fn item ->
      assert [%Item.File{name: "first.bin", section_id: "extra", field_id: "first"} = file] =
               item.files

      assert_content(client, item, file, first)

      {:ok, item} =
        Files.attach(client, item,
          name: "second.bin",
          content: second,
          section_id: "extra",
          field_id: "second"
        )

      assert length(item.files) == 2
      assert_content(client, item, Enum.find(item.files, &(&1.field_id == "second")), second)

      {:ok, item} = Files.delete(client, item, Enum.find(item.files, &(&1.field_id == "first")))
      assert [%Item.File{name: "second.bin"}] = item.files

      # A normal update keeps the files.
      {:ok, _} = Items.update(client, %{item | notes: "changed"})
      {:ok, item} = Items.get(client, vault_id, item.id)
      assert [%Item.File{name: "second.bin"}] = item.files
    end)
  end

  test "creates and replaces a document", %{client: client, vault_id: vault_id} do
    attrs = [category: :document, document: [name: "one.txt", content: "one"]]

    with_item(client, vault_id, attrs, fn item ->
      assert %Item{category: :document, document: %Item.File{name: "one.txt"}} = item
      assert_content(client, item, item.document, "one")

      {:ok, item} = Files.replace_document(client, item, name: "two.txt", content: "number two")
      assert item.document.name == "two.txt"
      assert_content(client, item, item.document, "number two")
    end)
  end
end
