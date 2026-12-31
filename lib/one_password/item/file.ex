defmodule OnePassword.Item.File do
  @moduledoc """
  Details of a file in an item. It does not hold the file's content.

  To get the content, see `OnePassword.Files.read/4`.

  `:section_id` and `:field_id` are `nil` for the main file of a document item.
  """

  alias OnePassword.{Codec, Error}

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

  @doc false
  def create_params(attrs) do
    attrs = required_attrs!(attrs, [:name, :content, :section_id, :field_id])

    %{
      name: attrs[:name],
      content: Base.encode64(attrs[:content]),
      sectionId: attrs[:section_id],
      fieldId: attrs[:field_id]
    }
  end

  @doc false
  def document_params(attrs) do
    attrs = required_attrs!(attrs, [:name, :content])
    %{name: attrs[:name], content: Base.encode64(attrs[:content])}
  end

  # The messages leave out values, because the content can be secret.
  defp required_attrs!(attrs, names) do
    attrs = Codec.validate_attrs!(attrs, names)

    for name <- names, not is_binary(attrs[name]) do
      raise ArgumentError, "a file needs a #{inspect(name)}, as a binary"
    end

    attrs
  end

  # The official SDKs accept both forms, so we do too.
  @doc false
  def content_from_wire(content) when is_binary(content) do
    with :error <- Base.decode64(content), do: content_error()
  end

  def content_from_wire(content) when is_list(content) do
    {:ok, :erlang.list_to_binary(content)}
  rescue
    ArgumentError -> content_error()
  end

  def content_from_wire(_content), do: content_error()

  defp content_error do
    {:error, %Error{type: :internal, message: "the 1Password core sent invalid file content"}}
  end
end
