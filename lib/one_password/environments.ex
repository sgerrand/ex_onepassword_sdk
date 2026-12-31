defmodule OnePassword.Environments do
  @moduledoc """
  Read and change 1Password Environments and the secrets in them.

  Where a function takes an `environment`, you can pass its ID or its name. You
  get an error if more than one Environment has that name. The same goes for
  secret names.

  Every function takes `:timeout` in milliseconds as an option.
  """

  alias OnePassword.{Client, Codec, Environment, Error}
  alias OnePassword.Environment.Secret

  @type result :: {:ok, Environment.t()} | {:error, Error.t()}
  @type secret_result :: {:ok, Secret.t()} | {:error, Error.t()}

  @doc "Lists the Environments that the account can see."
  @spec list(OnePassword.client(), keyword()) :: {:ok, [Environment.t()]} | {:error, Error.t()}
  def list(client, opts \\ []) do
    with {:ok, environments} <- Client.request(client, "EnvironmentsList", %{}, opts) do
      {:ok, Enum.map(environments, &Environment.from_wire/1)}
    end
  end

  @doc "Gets an Environment."
  @spec get(OnePassword.client(), String.t(), keyword()) :: result()
  def get(client, environment, opts \\ []) do
    environment_request(client, "EnvironmentsGet", %{environment_name_id: environment}, opts)
  end

  @doc "Creates an Environment. The name cannot be empty, or start or end with a space."
  @spec create(OnePassword.client(), String.t(), keyword()) :: result()
  def create(client, name, opts \\ []) do
    environment_request(client, "EnvironmentsCreate", %{environment_name: name}, opts)
  end

  @doc "Changes an Environment's name."
  @spec rename(OnePassword.client(), String.t(), String.t(), keyword()) :: result()
  def rename(client, environment, new_name, opts \\ []) do
    params = %{environment_name_id: environment, name: new_name}
    environment_request(client, "EnvironmentsEdit", params, opts)
  end

  @doc "Deletes an Environment and the secrets in it."
  @spec delete(OnePassword.client(), String.t(), keyword()) :: :ok | {:error, Error.t()}
  def delete(client, environment, opts \\ []) do
    Client.command(client, "EnvironmentsDelete", %{environment_name_id: environment}, opts)
  end

  @doc """
  Lists the secrets in an Environment.

      {:ok, secrets} = OnePassword.Environments.list_secrets(client, "my-app", reveal: true)
      Map.new(secrets, &{&1.name, &1.value})

  Options:

    * `:reveal` - set to `true` to get the values of concealed secrets. Default
      `false`, which holds those values back.
  """
  @spec list_secrets(OnePassword.client(), String.t(), keyword()) ::
          {:ok, [Secret.t()]} | {:error, Error.t()}
  def list_secrets(client, environment, opts \\ []) do
    {reveal, opts} = Keyword.pop(opts, :reveal, false)
    params = %{environment_name_id: environment, reveal: reveal}

    with {:ok, secrets} <- Client.request(client, "EnvironmentsListSecrets", params, opts) do
      {:ok, Enum.map(secrets, &Secret.from_wire/1)}
    end
  end

  @doc "Gets one secret by name. Takes `:reveal`, as in `list_secrets/3`."
  @spec get_secret(OnePassword.client(), String.t(), String.t(), keyword()) :: secret_result()
  def get_secret(client, environment, name, opts \\ []) do
    {reveal, opts} = Keyword.pop(opts, :reveal, false)
    params = %{environment_name_id: environment, secret_name: name, reveal: reveal}
    secret_request(client, "EnvironmentsGetSecret", params, opts)
  end

  @doc """
  Adds a secret to an Environment. `:name` is required.

      OnePassword.Environments.create_secret(client, "my-app", name: "API_KEY", value: key)

  You can also set `:value` and `:concealed`. A secret is concealed unless you
  pass `concealed: false`. Names can use letters, digits and `_`, and cannot
  start with a digit.
  """
  @spec create_secret(OnePassword.client(), String.t(), keyword(), keyword()) :: secret_result()
  def create_secret(client, environment, attrs, opts \\ []) do
    input = secret_input(attrs)
    input[:name] || raise ArgumentError, "a secret needs a :name"
    params = %{environment_name_id: environment, input: input}
    secret_request(client, "EnvironmentsCreateSecret", params, opts)
  end

  @doc """
  Changes a secret's `:name`, `:value` or `:concealed`. Anything you leave out
  stays the same.
  """
  @spec update_secret(OnePassword.client(), String.t(), String.t(), keyword(), keyword()) ::
          secret_result()
  def update_secret(client, environment, name, attrs, opts \\ []) do
    params = %{environment_name_id: environment, secret_name: name, input: secret_input(attrs)}
    secret_request(client, "EnvironmentsEditSecret", params, opts)
  end

  @doc "Deletes one secret from an Environment."
  @spec delete_secret(OnePassword.client(), String.t(), String.t(), keyword()) ::
          :ok | {:error, Error.t()}
  def delete_secret(client, environment, name, opts \\ []) do
    params = %{environment_name_id: environment, secret_name: name}
    Client.command(client, "EnvironmentsDeleteSecret", params, opts)
  end

  defp secret_input(attrs) do
    attrs |> Codec.validate_attrs!([:name, :value, :concealed]) |> Map.new()
  end

  defp environment_request(client, method, params, opts) do
    with {:ok, environment} <- Client.request(client, method, params, opts) do
      {:ok, Environment.from_wire(environment)}
    end
  end

  defp secret_request(client, method, params, opts) do
    with {:ok, secret} <- Client.request(client, method, params, opts) do
      {:ok, Secret.from_wire(secret)}
    end
  end
end
