defmodule OnePassword.Environment do
  @moduledoc """
  A 1Password Environment: a named set of secrets, such as those for one app.

  This holds the Environment's details only. To read its secrets, use
  `OnePassword.Environments.list_secrets/3`.
  """

  import OnePassword.Codec

  @enforce_keys [:id, :name]
  defstruct [:id, :name, :content_version, :created_at, :updated_at]

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          content_version: non_neg_integer(),
          created_at: DateTime.t(),
          updated_at: DateTime.t()
        }

  @doc false
  def from_wire(map) do
    %__MODULE__{
      id: map["id"],
      name: map["name"],
      content_version: map["contentVersion"],
      created_at: time_from_wire(map["createdAt"]),
      updated_at: time_from_wire(map["updatedAt"])
    }
  end
end
