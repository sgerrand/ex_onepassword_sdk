defmodule OnePassword.Vault do
  @moduledoc """
  A vault.

  What you get depends on the call:

    * `:created_at` and `:updated_at` are set by `OnePassword.Vaults.list/2` and
      `OnePassword.Vaults.get_overview/3`, and are `nil` otherwise.
    * `:access` says who can use the vault. It is set by
      `OnePassword.Vaults.get/3` with `access: true`, and is `nil` otherwise.
  """

  import Bitwise
  import OnePassword.Codec

  @enforce_keys [:id, :title]
  defstruct [
    :id,
    :title,
    :description,
    :type,
    :active_item_count,
    :content_version,
    :attribute_version,
    :created_at,
    :updated_at,
    :access
  ]

  @type permission ::
          :recover_vault
          | :manage_vault
          | :reveal_item_password
          | :read_items
          | :update_items
          | :create_items
          | :archive_items
          | :delete_items
          | :update_item_history
          | :send_items
          | :import_items
          | :export_items
          | :print_items

  @type access :: %{
          vault_id: String.t(),
          accessor_type: :user | :group | :broker | String.t(),
          accessor_id: String.t(),
          permissions: [permission()]
        }

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          description: String.t(),
          type: :personal | :everyone | :transfer | :user_created | :unsupported | String.t(),
          active_item_count: non_neg_integer(),
          content_version: non_neg_integer(),
          attribute_version: non_neg_integer(),
          created_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil,
          access: [access()] | nil
        }

  @permissions [
    recover_vault: 1,
    manage_vault: 2,
    reveal_item_password: 16,
    read_items: 32,
    update_items: 64,
    create_items: 128,
    archive_items: 256,
    delete_items: 512,
    update_item_history: 1024,
    send_items: 1_048_576,
    import_items: 2_097_152,
    export_items: 4_194_304,
    print_items: 8_388_608
  ]

  @doc false
  defenum(:type,
    personal: "personal",
    everyone: "everyone",
    transfer: "transfer",
    user_created: "userCreated",
    unsupported: "unsupported"
  )

  @doc false
  defenum(:accessor_type, user: "user", group: "group", broker: "broker")

  @doc false
  def from_wire(map) do
    %__MODULE__{
      id: map["id"],
      title: map["title"],
      description: map["description"],
      type: type_from_wire(map["vaultType"]),
      active_item_count: map["activeItemCount"],
      content_version: map["contentVersion"],
      attribute_version: map["attributeVersion"],
      created_at: time_from_wire(map["createdAt"]),
      updated_at: time_from_wire(map["updatedAt"]),
      access: map["access"] && Enum.map(map["access"], &access_from_wire/1)
    }
  end

  @doc false
  def access_from_wire(map) do
    %{
      vault_id: map["vaultUuid"],
      accessor_type: accessor_type_from_wire(map["accessorType"]),
      accessor_id: map["accessorUuid"],
      permissions: permissions_from_wire(map["permissions"])
    }
  end

  @doc false
  def permissions_from_wire(bits) do
    for {name, bit} <- @permissions, (bits &&& bit) != 0, do: name
  end

  @doc false
  def permissions_to_wire(names) do
    Enum.reduce(names, 0, fn name, bits ->
      case Keyword.fetch(@permissions, name) do
        {:ok, bit} -> bits ||| bit
        :error -> raise ArgumentError, "unknown vault permission #{inspect(name)}"
      end
    end)
  end
end
