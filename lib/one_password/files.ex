defmodule OnePassword.Files do
  @moduledoc """
  Read and change the files in an item.

  An item can hold files in two ways:

    * Any item can have files in its sections. They are in `item.files`.
    * A document item also has one main file. It is in `item.document`.

  To add files when you create an item, see `OnePassword.Items.create/4`.

  Content is a binary, and the whole file is held in memory. A request can carry
  about 35 MB of files. Functions that change an item return the new version of
  it. Use that one for your next change.

  A client makes one call at a time, so a big file holds up other calls on the same
  client. If you move many files, start a second client for them.

  Every function takes `:timeout` in milliseconds as an option. A call stops after
  60 seconds, even if `:timeout` is longer.
  """

  alias OnePassword.{Client, Error, Item, Items}

  @doc """
  Reads the content of a file.

      {:ok, item} = OnePassword.Items.get(client, vault_id, item_id)
      {:ok, content} = OnePassword.Files.read(client, item, hd(item.files))
      {:ok, content} = OnePassword.Files.read(client, item, item.document)
  """
  @spec read(OnePassword.client(), Item.t(), Item.File.t(), keyword()) ::
          {:ok, binary()} | {:error, Error.t()}
  def read(client, %Item{} = item, %Item.File{} = file, opts \\ []) do
    params = %{vault_id: item.vault_id, item_id: item.id, attr: Item.File.document_to_wire(file)}

    with {:ok, content} <- Client.request(client, "ItemsFilesRead", params, opts) do
      Item.File.content_from_wire(content)
    end
  end

  @doc """
  Adds a file to a section of an item.

      OnePassword.Files.attach(client, item,
        name: "ca.pem",
        content: File.read!("ca.pem"),
        section_id: "certificates",
        field_id: "ca"
      )

  All four values are required. Choose a `:field_id` that the item does not use yet.
  """
  @spec attach(OnePassword.client(), Item.t(), keyword(), keyword()) :: Items.result()
  def attach(client, %Item{} = item, attrs, opts \\ []) do
    params = %{item: Item.to_wire(item), file_params: Item.File.create_params(attrs)}
    item_request(client, "ItemsFilesAttach", params, opts)
  end

  @doc """
  Deletes a file from a section of an item.

  It cannot delete the main file of a document item. Use `replace_document/4` to
  change that one.
  """
  @spec delete(OnePassword.client(), Item.t(), Item.File.t(), keyword()) :: Items.result()
  def delete(client, item, file, opts \\ [])

  def delete(_client, %Item{}, %Item.File{section_id: nil}, _opts) do
    raise ArgumentError, "the main file of a document item cannot be deleted"
  end

  def delete(client, %Item{} = item, %Item.File{} = file, opts) do
    params = %{item: Item.to_wire(item), section_id: file.section_id, field_id: file.field_id}
    item_request(client, "ItemsFilesDelete", params, opts)
  end

  @doc """
  Replaces the main file of a document item. `:name` and `:content` are required.

      OnePassword.Files.replace_document(client, item, name: "plan.pdf", content: pdf)
  """
  @spec replace_document(OnePassword.client(), Item.t(), keyword(), keyword()) :: Items.result()
  def replace_document(client, %Item{} = item, attrs, opts \\ []) do
    params = %{item: Item.to_wire(item), doc_params: Item.File.document_params(attrs)}
    item_request(client, "ItemsFilesReplaceDocument", params, opts)
  end

  defp item_request(client, method, params, opts) do
    with {:ok, item} <- Client.request(client, method, params, opts) do
      {:ok, Item.from_wire(item)}
    end
  end
end
