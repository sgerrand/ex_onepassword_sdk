defmodule OnePassword.Secrets do
  @moduledoc """
  Read secrets by reference and make passwords.

  A secret reference looks like `op://vault/item/field` or
  `op://vault/item/section/field`.

  Functions that take a client also take `:timeout` in milliseconds. A client
  handles one call at a time, so the wait includes calls ahead of yours.
  """

  alias OnePassword.{Client, Core, Error, ResolvedReference}

  @doc """
  Gets the secret that a reference points to.

      {:ok, password} = OnePassword.Secrets.resolve(client, "op://prod/db/password")
  """
  @spec resolve(OnePassword.client(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, Error.t()}
  def resolve(client, reference, opts \\ []) when is_binary(reference) do
    Client.request(client, "SecretsResolve", %{secret_reference: reference}, opts)
  end

  @doc "Same as `resolve/3`, but returns the secret or raises `OnePassword.Error`."
  @spec resolve!(OnePassword.client(), String.t(), keyword()) :: String.t()
  def resolve!(client, reference, opts \\ []) do
    case resolve(client, reference, opts) do
      {:ok, secret} -> secret
      {:error, error} -> raise error
    end
  end

  @doc """
  Gets many secrets in one call.

  Returns a map with one result per reference, so some can fail while others work.
  """
  @spec resolve_all(OnePassword.client(), [String.t()], keyword()) ::
          {:ok, %{String.t() => {:ok, ResolvedReference.t()} | {:error, Error.t()}}}
          | {:error, Error.t()}
  def resolve_all(client, references, opts \\ []) when is_list(references) do
    params = %{secret_references: references}

    with {:ok, %{"individualResponses" => responses}} <-
           Client.request(client, "SecretsResolveAll", params, opts) do
      {:ok, Map.new(responses, fn {reference, response} -> {reference, result(response)} end)}
    end
  end

  @doc """
  Checks that a reference is well formed. Does not contact 1Password.

      iex> OnePassword.Secrets.validate_reference("op://vault/item/field")
      :ok
  """
  @spec validate_reference(String.t()) :: :ok | {:error, Error.t()}
  def validate_reference(reference) when is_binary(reference) do
    with {:ok, _} <- offline("ValidateSecretReference", %{secret_reference: reference}), do: :ok
  end

  @doc """
  Makes a password. Does not contact 1Password.

  Recipes:

    * `{:random, length: 20, digits: true, symbols: true}`
    * `{:pin, length: 6}`

  The values shown are the defaults.
  """
  @spec generate_password({:random | :pin, keyword()}) :: {:ok, String.t()} | {:error, Error.t()}
  def generate_password(recipe \\ {:random, []}) do
    with {:ok, %{"password" => password}} <-
           offline("GeneratePassword", %{recipe: encode_recipe(recipe)}) do
      {:ok, password}
    end
  end

  defp encode_recipe({:random, opts}) do
    opts = Keyword.validate!(opts, length: 20, digits: true, symbols: true)

    %{
      type: "Random",
      parameters: %{
        length: opts[:length],
        includeDigits: opts[:digits],
        includeSymbols: opts[:symbols]
      }
    }
  end

  defp encode_recipe({:pin, opts}) do
    opts = Keyword.validate!(opts, length: 6)
    %{type: "Pin", parameters: %{length: opts[:length]}}
  end

  # These methods need no login, so a short-lived core is enough.
  defp offline(method, params) do
    case Core.Wasm.new() do
      {:ok, core} ->
        Core.request(Core.Wasm, core, nil, method, params)

      {:error, reason} ->
        {:error, %Error{type: :internal, message: "could not load the core: #{reason}"}}
    end
  end

  defp result(%{"error" => %{} = error}), do: {:error, Error.from_reference(error)}

  defp result(%{"content" => %{} = content}) do
    {:ok,
     %ResolvedReference{
       secret: content["secret"],
       item_id: content["itemId"],
       vault_id: content["vaultId"]
     }}
  end
end
