defmodule OnePassword.Error do
  @moduledoc """
  An error from 1Password.

    * `:type` - an atom you can match on, such as `:rate_limit_exceeded`.
      Errors this library does not know have the type `:other`.
    * `:name` - the name 1Password gave the error, or `nil`.
    * `:message` - text for humans.
  """

  defexception [:type, :name, :message]

  @type t :: %__MODULE__{type: atom(), name: String.t() | nil, message: String.t()}

  @core_types %{
    "AuthExpired" => :auth_expired,
    "DesktopSessionExpired" => :desktop_session_expired,
    "InvalidConfiguration" => :invalid_configuration,
    "ParsingSecretReference" => :invalid_reference,
    "RateLimitExceeded" => :rate_limit_exceeded,
    "ServiceAccountTokenParsing" => :invalid_token
  }

  @reference_types %{
    "parsing" => {:invalid_reference, "the secret reference is not valid"},
    "fieldNotFound" => {:field_not_found, "no field matched the secret reference"},
    "vaultNotFound" => {:vault_not_found, "no vault matched the secret reference"},
    "tooManyVaults" => {:too_many_vaults, "more than one vault matched the secret reference"},
    "itemNotFound" => {:item_not_found, "no item matched the secret reference"},
    "tooManyItems" => {:too_many_items, "more than one item matched the secret reference"},
    "tooManyMatchingFields" =>
      {:too_many_fields, "more than one field matched the secret reference"},
    "noMatchingSections" => {:section_not_found, "no section matched the secret reference"}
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
  def from_reference(%{"type" => name} = error) do
    {type, default} =
      Map.get(@reference_types, name, {:other, "could not resolve the secret reference: #{name}"})

    message = if is_binary(error["message"]), do: error["message"], else: default
    %__MODULE__{type: type, name: name, message: message}
  end
end
