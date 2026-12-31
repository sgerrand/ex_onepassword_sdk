defmodule OnePassword.FilesTest do
  use ExUnit.Case, async: true

  alias OnePassword.{Error, Files, Fixtures, Item, Items, StubCore}

  # Not valid UTF-8, so it would break if it went through as text.
  @content <<0, 255, "s3cret">>
  @file_attrs [name: "a.bin", content: @content, section_id: "s1", field_id: "f"]
  @file_wire %{
    "name" => "a.bin",
    "content" => Base.encode64(@content),
    "sectionId" => "s1",
    "fieldId" => "f"
  }

  setup do
    client = start_supervised!({OnePassword, StubCore.client_opts()})
    %{client: client, item: Item.from_wire(Fixtures.item())}
  end

  defp assert_sent(name) do
    assert_received {:invoke, %{"parameters" => %{"name" => ^name, "parameters" => sent}}}
    sent
  end

  test "read returns the bytes of a file", %{client: client, item: item} do
    assert {:ok, <<0, 255, 1>>} = Files.read(client, item, hd(item.files))

    assert assert_sent("ItemsFilesRead") == %{
             "vault_id" => "v1",
             "item_id" => "i1",
             "attr" => %{"id" => "f1", "name" => "a.txt", "size" => 9}
           }

    # The core may also send a list of numbers.
    assert {:ok, <<0, 255, 1>>} = Files.read(client, item, item.document)
  end

  test "read reports content that it cannot decode", %{client: client, item: item} do
    for id <- ["bad-text", "bad-list"] do
      file = %Item.File{id: id, name: "n", size: 1}
      assert {:error, %Error{type: :internal} = error} = Files.read(client, item, file)
      refute inspect(error) =~ "s3cret"
    end
  end

  test "attach, delete and replace_document send the item", %{client: client, item: item} do
    wire = Fixtures.item()

    assert {:ok, %Item{id: "i1"}} = Files.attach(client, item, @file_attrs)
    assert assert_sent("ItemsFilesAttach") == %{"item" => wire, "file_params" => @file_wire}

    assert {:ok, %Item{id: "i1"}} = Files.delete(client, item, hd(item.files))

    assert assert_sent("ItemsFilesDelete") ==
             %{"item" => wire, "section_id" => "s1", "field_id" => "file"}

    assert {:ok, %Item{id: "i1"}} =
             Files.replace_document(client, item, name: "a.bin", content: @content)

    assert assert_sent("ItemsFilesReplaceDocument") ==
             %{"item" => wire, "doc_params" => Map.take(@file_wire, ["name", "content"])}
  end

  test "Items.create sends files and a document", %{client: client} do
    {:ok, _} =
      Items.create(client, "v1",
        category: :document,
        title: "t",
        document: [name: "a.bin", content: @content],
        files: [@file_attrs]
      )

    %{"params" => sent} = assert_sent("ItemsCreate")
    assert sent["files"] == [@file_wire]
    assert sent["document"] == Map.take(@file_wire, ["name", "content"])
  end

  test "bad input raises before anything is sent", %{client: client, item: item} do
    calls = [
      fn -> Files.attach(client, item, Keyword.delete(@file_attrs, :section_id)) end,
      fn -> Files.attach(client, item, [{:nmae, "x"} | @file_attrs]) end,
      fn -> Files.attach(client, item, Keyword.put(@file_attrs, :content, [@content])) end,
      fn -> Files.replace_document(client, item, content: @content) end,
      fn -> Files.delete(client, item, item.document) end,
      fn -> Items.create(client, "v1", category: :document, title: "t", files: [[name: "x"]]) end
    ]

    for call <- calls do
      error = assert_raise ArgumentError, call
      refute Exception.message(error) =~ "s3cret"
    end

    refute_received {:invoke, _}
  end
end
