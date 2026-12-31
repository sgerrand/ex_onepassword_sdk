defmodule OnePassword.Item.Section do
  @moduledoc "A named group of fields in an item."

  @enforce_keys [:id, :title]
  defstruct [:id, :title]

  @type t :: %__MODULE__{id: String.t(), title: String.t()}

  @doc false
  def from_wire(map), do: %__MODULE__{id: map["id"], title: map["title"]}

  @doc false
  def to_wire(%__MODULE__{} = section), do: %{id: section.id, title: section.title}
end
