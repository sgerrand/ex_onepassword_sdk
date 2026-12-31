defmodule OnePassword.ItemsTest do
  use ExUnit.Case, async: true

  alias OnePassword.{Error, Fixtures, Item, ItemOverview, Items, StubCore}

  setup do
    %{client: start_supervised!({OnePassword, StubCore.client_opts()})}
  end

  test "get decodes an item", %{client: client} do
    assert {:ok, %Item{} = item} = Items.get(client, "v1", "i1")

    assert %{category: :login, vault_id: "v1", version: 3, notes: "s3cret-note"} = item
    assert item.created_at == ~U[2026-01-02 03:04:05Z]
    assert item.document == %Item.File{id: "d1", name: "d.pdf", size: 10}

    assert item.files == [
             %Item.File{id: "f1", name: "a.txt", size: 9, section_id: "s1", field_id: "file"}
           ]

    assert [%Item.Website{autofill: :exact_domain}] = item.websites

    fields = Map.new(item.fields, &{&1.id, &1})
    assert %{type: :concealed, value: "s3cret-value", section_id: "s1"} = fields["password"]
    assert fields["otp"].details == {:otp, %{code: "s3cret-code", error: nil}}
    assert {:ssh_key, %{fingerprint: "fp"}} = fields["key"].details
    assert {:address, %{city: "C"}} = fields["addr"].details
    assert fields["future"].type == "BrandNewType"
  end

  test "inspect hides secrets", %{client: client} do
    {:ok, item} = Items.get(client, "v1", "i1")
    refute inspect(item, limit: :infinity) =~ "s3cret"
  end

  test "update sends back everything that get returned", %{client: client} do
    {:ok, item} = Items.get(client, "v1", "i1")
    assert {:ok, ^item} = Items.update(client, item)

    assert_received {:invoke, %{"parameters" => %{"name" => "ItemsPut", "parameters" => sent}}}
    assert sent == %{"item" => Fixtures.item()}
  end

  test "list decodes overviews and sends the filter", %{client: client} do
    assert {:ok, [%ItemOverview{id: "i1", state: :archived}]} =
             Items.list(client, "v1", state: :archived)

    assert_received {:invoke, %{"parameters" => %{"parameters" => %{"filters" => [filter]}}}}

    assert filter == %{
             "type" => "ByState",
             "content" => %{"active" => false, "archived" => true}
           }
  end

  test "batch calls give one result per item", %{client: client} do
    for {:ok, results} <- [
          Items.get_all(client, "v1", ["i1", "i2", "i3"]),
          Items.create_all(client, "v1", [[category: :login, title: "t"]])
        ] do
      assert [
               {:ok, %Item{id: "i1"}},
               {:error, %Error{type: :item_not_found}},
               {:error, %Error{type: :invalid_item, message: "no title"}}
             ] = results
    end

    assert {:ok, %{"i1" => :ok, "i2" => :ok, "i3" => {:error, %Error{type: :permission_denied}}}} =
             Items.delete_all(client, "v1", ["i1", "i2", "i3"])
  end

  test "delete and archive return :ok", %{client: client} do
    assert :ok = Items.delete(client, "v1", "i1")
    assert :ok = Items.archive(client, "v1", "i1")
  end

  test "create rejects bad input before sending it", %{client: client} do
    for attrs <- [
          [title: "t"],
          [category: :nope, title: "t"],
          [category: :login],
          [category: :login, title: "t", colour: "red"]
        ] do
      attrs = [notes: "s3cret"] ++ attrs
      error = assert_raise ArgumentError, fn -> Items.create(client, "v1", attrs) end
      refute Exception.message(error) =~ "s3cret"
    end

    refute_received {:invoke, _}
  end
end
