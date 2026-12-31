defmodule OnePassword.ItemOverview do
  @moduledoc """
  A short view of an item, as returned by `OnePassword.Items.list/3`.

  It has no fields or secrets. Use `OnePassword.Items.get/4` for those.
  """

  import OnePassword.Codec
  alias OnePassword.Item

  @enforce_keys [:id, :title, :category, :vault_id, :state]
  defstruct [
    :id,
    :title,
    :category,
    :vault_id,
    :state,
    :created_at,
    :updated_at,
    websites: [],
    tags: []
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          category: Item.category(),
          vault_id: String.t(),
          state: :active | :archived | String.t(),
          created_at: DateTime.t(),
          updated_at: DateTime.t(),
          websites: [Item.Website.t()],
          tags: [String.t()]
        }

  @doc false
  defenum(:state, active: "active", archived: "archived")

  @doc false
  def from_wire(map) do
    %__MODULE__{
      id: map["id"],
      title: map["title"],
      category: Item.category_from_wire(map["category"]),
      vault_id: map["vaultId"],
      state: state_from_wire(map["state"]),
      created_at: time_from_wire(map["createdAt"]),
      updated_at: time_from_wire(map["updatedAt"]),
      websites: Enum.map(map["websites"], &Item.Website.from_wire/1),
      tags: map["tags"]
    }
  end
end
