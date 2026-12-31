defmodule OnePassword.Items do
  @moduledoc """
  Read and change items in a vault.

  Every function takes `:timeout` in milliseconds as an option.
  """

  alias OnePassword.{Client, Codec, Error, Item, ItemOverview}

  @type result :: {:ok, Item.t()} | {:error, Error.t()}

  @doc """
  Lists the items in a vault.

  Options:

    * `:state` - `:active` (the default), `:archived` or `:all`
  """
  @spec list(OnePassword.client(), String.t(), keyword()) ::
          {:ok, [ItemOverview.t()]} | {:error, Error.t()}
  def list(client, vault_id, opts \\ []) do
    {state, opts} = Keyword.pop(opts, :state, :active)
    params = %{vault_id: vault_id, filters: [state_filter(state)]}

    with {:ok, items} <- Client.request(client, "ItemsList", params, opts) do
      {:ok, Enum.map(items, &ItemOverview.from_wire/1)}
    end
  end

  @doc "Gets one item with all its fields."
  @spec get(OnePassword.client(), String.t(), String.t(), keyword()) :: result()
  def get(client, vault_id, item_id, opts \\ []) do
    item_request(client, "ItemsGet", %{vault_id: vault_id, item_id: item_id}, opts)
  end

  @doc "Gets many items from one vault. Results are in the order 1Password returns them."
  @spec get_all(OnePassword.client(), String.t(), [String.t()], keyword()) ::
          {:ok, [result()]} | {:error, Error.t()}
  def get_all(client, vault_id, item_ids, opts \\ []) when is_list(item_ids) do
    batch_request(client, "ItemsGetAll", %{vault_id: vault_id, item_ids: item_ids}, opts)
  end

  @doc """
  Creates an item.

      OnePassword.Items.create(client, vault_id,
        category: :login,
        title: "Database",
        fields: [
          %OnePassword.Item.Field{id: "username", title: "username", type: :text, value: "app"},
          %OnePassword.Item.Field{id: "password", title: "password", type: :concealed, value: pw}
        ]
      )

  `:category` and `:title` are required. You can also set `:fields`, `:sections`,
  `:notes`, `:tags` and `:websites`.

  To add files, set `:files` to a list. Each entry takes the same values as
  `OnePassword.Files.attach/4`. Its `:section_id` must match one of the `:sections`.

      OnePassword.Items.create(client, vault_id,
        category: :server,
        title: "Web server",
        sections: [%OnePassword.Item.Section{id: "certificates", title: "Certificates"}],
        files: [[name: "ca.pem", content: pem, section_id: "certificates", field_id: "ca"]]
      )

  An item with the category `:document` has one main file. Set it with `:document`:

      OnePassword.Items.create(client, vault_id,
        category: :document,
        title: "Plan",
        document: [name: "plan.pdf", content: pdf]
      )
  """
  @spec create(OnePassword.client(), String.t(), keyword(), keyword()) :: result()
  def create(client, vault_id, attrs, opts \\ []) do
    item_request(client, "ItemsCreate", %{params: create_params(vault_id, attrs)}, opts)
  end

  @doc "Creates many items in one vault. Each entry takes the same values as `create/4`."
  @spec create_all(OnePassword.client(), String.t(), [keyword()], keyword()) ::
          {:ok, [result()]} | {:error, Error.t()}
  def create_all(client, vault_id, items, opts \\ []) when is_list(items) do
    params = %{vault_id: vault_id, params: Enum.map(items, &create_params(vault_id, &1))}
    batch_request(client, "ItemsCreateAll", params, opts)
  end

  @doc """
  Saves a changed item. Get the item first, change it, then pass it here.

      {:ok, item} = OnePassword.Items.get(client, vault_id, item_id)
      {:ok, item} = OnePassword.Items.update(client, %{item | title: "New title"})
  """
  @spec update(OnePassword.client(), Item.t(), keyword()) :: result()
  def update(client, %Item{} = item, opts \\ []) do
    item_request(client, "ItemsPut", %{item: Item.to_wire(item)}, opts)
  end

  @doc "Moves an item to the archive."
  @spec archive(OnePassword.client(), String.t(), String.t(), keyword()) ::
          :ok | {:error, Error.t()}
  def archive(client, vault_id, item_id, opts \\ []) do
    Client.command(client, "ItemsArchive", %{vault_id: vault_id, item_id: item_id}, opts)
  end

  @doc "Deletes an item."
  @spec delete(OnePassword.client(), String.t(), String.t(), keyword()) ::
          :ok | {:error, Error.t()}
  def delete(client, vault_id, item_id, opts \\ []) do
    Client.command(client, "ItemsDelete", %{vault_id: vault_id, item_id: item_id}, opts)
  end

  @doc "Deletes many items from one vault. Returns a map with one result per item ID."
  @spec delete_all(OnePassword.client(), String.t(), [String.t()], keyword()) ::
          {:ok, %{String.t() => :ok | {:error, Error.t()}}} | {:error, Error.t()}
  def delete_all(client, vault_id, item_ids, opts \\ []) when is_list(item_ids) do
    params = %{vault_id: vault_id, item_ids: item_ids}

    with {:ok, %{"individualResponses" => responses}} <-
           Client.request(client, "ItemsDeleteAll", params, opts) do
      {:ok,
       Map.new(responses, fn
         {id, %{"error" => %{} = error}} -> {id, {:error, Error.from_variant(error)}}
         {id, _done} -> {id, :ok}
       end)}
    end
  end

  defp item_request(client, method, params, opts) do
    with {:ok, item} <- Client.request(client, method, params, opts) do
      {:ok, Item.from_wire(item)}
    end
  end

  defp batch_request(client, method, params, opts) do
    with {:ok, %{"individualResponses" => responses}} <-
           Client.request(client, method, params, opts) do
      {:ok,
       Enum.map(responses, fn
         %{"error" => %{} = error} -> {:error, Error.from_variant(error)}
         %{"content" => item} -> {:ok, Item.from_wire(item)}
       end)}
    end
  end

  defp create_params(vault_id, attrs) do
    attrs =
      Codec.validate_attrs!(attrs, [
        :category,
        :title,
        :notes,
        :document,
        fields: [],
        files: [],
        sections: [],
        tags: [],
        websites: []
      ])

    Codec.drop_nils(%{
      vaultId: vault_id,
      category: Item.category_to_wire(attrs[:category]),
      title: attrs[:title] || raise(ArgumentError, "an item needs a :title"),
      notes: attrs[:notes],
      document: attrs[:document] && Item.File.document_params(attrs[:document]),
      files: Enum.map(attrs[:files], &Item.File.create_params/1),
      fields: Enum.map(attrs[:fields], &Item.Field.to_wire/1),
      sections: Enum.map(attrs[:sections], &Item.Section.to_wire/1),
      tags: attrs[:tags],
      websites: Enum.map(attrs[:websites], &Item.Website.to_wire/1)
    })
  end

  defp state_filter(state) when state in [:active, :archived, :all] do
    content = %{active: state != :archived, archived: state != :active}
    %{type: "ByState", content: content}
  end
end
