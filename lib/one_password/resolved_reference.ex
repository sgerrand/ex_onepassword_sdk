defmodule OnePassword.ResolvedReference do
  @moduledoc """
  A secret and the item and vault it came from.

  The secret is hidden when you inspect the struct.
  """

  @derive {Inspect, except: [:secret]}
  @enforce_keys [:secret, :item_id, :vault_id]
  defstruct [:secret, :item_id, :vault_id]

  @type t :: %__MODULE__{secret: String.t(), item_id: String.t(), vault_id: String.t()}
end
