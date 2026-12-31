defmodule OnePassword.Environment.Secret do
  @moduledoc """
  A secret in a 1Password Environment.

  When `:concealed` is true, `:value` holds the real value only if you asked for
  it with `reveal: true`. If you did not, it is an empty string.

  The value is hidden when you inspect the struct.
  """

  @derive {Inspect, except: [:value]}
  @enforce_keys [:name, :value, :concealed]
  defstruct [:name, :value, :concealed]

  @type t :: %__MODULE__{name: String.t(), value: String.t(), concealed: boolean()}

  @doc false
  def from_wire(map) do
    %__MODULE__{name: map["name"], value: map["value"], concealed: map["concealed"]}
  end
end
