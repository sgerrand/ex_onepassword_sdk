defmodule OnePassword.Error do
  @moduledoc """
  An error from 1Password.

    * `:type` - an atom you can match on, such as `:rate_limit_exceeded`.
      Errors this library does not know have the type `:other`. If 1Password
      could not be reached, the type is `:connection_failed`.
    * `:name` - the name 1Password gave the error, or `nil`.
    * `:message` - text for humans.
  """

  defexception [:type, :name, :message]

  @type t :: %__MODULE__{type: atom(), name: String.t() | nil, message: String.t()}

  @core_types %{
    "AuthExpired" => :auth_expired,
    "ConnectionFailed" => :connection_failed,
    "DesktopSessionExpired" => :desktop_session_expired,
    "InvalidConfiguration" => :invalid_configuration,
    "ParsingSecretReference" => :invalid_reference,
    "RateLimitExceeded" => :rate_limit_exceeded,
    "ServiceAccountTokenParsing" => :invalid_token
  }

  @variants %{
    # Reasons that one part of a batch failed.
    "parsing" => {:invalid_reference, "the secret reference is not valid"},
    "fieldNotFound" => {:field_not_found, "no field matched the secret reference"},
    "vaultNotFound" => {:vault_not_found, "no vault matched the secret reference"},
    "tooManyVaults" => {:too_many_vaults, "more than one vault matched the secret reference"},
    "itemNotFound" => {:item_not_found, "no item matched"},
    "tooManyItems" => {:too_many_items, "more than one item matched the secret reference"},
    "tooManyMatchingFields" =>
      {:too_many_fields, "more than one field matched the secret reference"},
    "noMatchingSections" => {:section_not_found, "no section matched the secret reference"},
    "itemValidationError" => {:invalid_item, "the item is not valid"},
    "itemStatusPermissionError" =>
      {:permission_denied, "you do not have permission to change this item"},
    "itemStatusIncorrectItemVersion" =>
      {:version_conflict, "the item has changed since you read it"},
    "itemStatusFileNotFound" => {:file_not_found, "a file in the item does not exist"},
    "itemStatusTooBig" => {:item_too_big, "the item is too big"},
    "internal" => {:internal, "1Password had an internal error"}
  }

  @doc false
  def from_core(raw) do
    case JSON.decode(raw) do
      {:ok, %{"name" => name, "message" => message}} ->
        %__MODULE__{type: Map.get(@core_types, name, :other), name: name, message: message}

      _not_a_core_error ->
        %__MODULE__{type: :internal, message: raw}
    end
  end

  @doc false
  def from_variant(%{"type" => name} = error) do
    {type, default} =
      Map.get(@variants, name, {:other, "1Password returned the error #{name}"})

    message = if is_binary(error["message"]), do: error["message"], else: default
    %__MODULE__{type: type, name: name, message: message}
  end
end
