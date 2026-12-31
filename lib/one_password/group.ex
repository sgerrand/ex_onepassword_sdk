defmodule OnePassword.Group do
  @moduledoc """
  A group of people in a 1Password account.

  `:vault_access` lists the vaults the group can use. It is set by
  `OnePassword.Groups.get/3` with `vault_access: true`, and is `nil` otherwise.
  """

  import OnePassword.Codec
  alias OnePassword.Vault

  @enforce_keys [:id, :title]
  defstruct [:id, :title, :description, :type, :state, :vault_access]

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          description: String.t(),
          type:
            :owners
            | :administrators
            | :recovery
            | :external_account_managers
            | :team_members
            | :user_defined
            | :unsupported
            | String.t(),
          state: :active | :deleted | :unsupported | String.t(),
          vault_access: [Vault.access()] | nil
        }

  @doc false
  defenum(:type,
    owners: "owners",
    administrators: "administrators",
    recovery: "recovery",
    external_account_managers: "externalAccountManagers",
    team_members: "teamMembers",
    user_defined: "userDefined",
    unsupported: "unsupported"
  )

  @doc false
  defenum(:state, active: "active", deleted: "deleted", unsupported: "unsupported")

  @doc false
  def from_wire(map) do
    %__MODULE__{
      id: map["id"],
      title: map["title"],
      description: map["description"],
      type: type_from_wire(map["groupType"]),
      state: state_from_wire(map["state"]),
      vault_access: map["vaultAccess"] && Enum.map(map["vaultAccess"], &Vault.access_from_wire/1)
    }
  end
end
