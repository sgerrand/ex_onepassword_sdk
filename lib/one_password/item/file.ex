defmodule OnePassword.Item.File do
  @moduledoc """
  Details of a file in an item. It does not hold the file's content.

  `:section_id` and `:field_id` are `nil` for the main file of a document item.
  """

  @enforce_keys [:id, :name, :size]
  defstruct [:id, :name, :size, :section_id, :field_id]

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          size: non_neg_integer(),
          section_id: String.t() | nil,
          field_id: String.t() | nil
        }

  @doc false
  def from_wire(%{"attributes" => attributes} = map) do
    %{document_from_wire(attributes) | section_id: map["sectionId"], field_id: map["fieldId"]}
  end

  @doc false
  def to_wire(%__MODULE__{} = file) do
    %{attributes: document_to_wire(file), sectionId: file.section_id, fieldId: file.field_id}
  end

  @doc false
  def document_from_wire(nil), do: nil

  def document_from_wire(map),
    do: %__MODULE__{id: map["id"], name: map["name"], size: map["size"]}

  @doc false
  def document_to_wire(nil), do: nil
  def document_to_wire(%__MODULE__{} = file), do: Map.take(file, [:id, :name, :size])
end
