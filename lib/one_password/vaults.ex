defmodule OnePassword.Vaults do
  @moduledoc """
  Read and change vaults, and set which groups can use them.

  Every function takes `:timeout` in milliseconds as an option. Group functions
  take a list of `t:OnePassword.Vault.permission/0`.
  """

  alias OnePassword.{Client, Codec, Error, Vault}

  @type result :: {:ok, Vault.t()} | {:error, Error.t()}

  @doc "Lists the vaults that the account can see."
  @spec list(OnePassword.client(), keyword()) :: {:ok, [Vault.t()]} | {:error, Error.t()}
  def list(client, opts \\ []) do
    with {:ok, vaults} <- Client.request(client, "VaultsList", %{params: nil}, opts) do
      {:ok, Enum.map(vaults, &Vault.from_wire/1)}
    end
  end

  @doc "Gets a vault's basic details, with its created and updated times."
  @spec get_overview(OnePassword.client(), String.t(), keyword()) :: result()
  def get_overview(client, vault_id, opts \\ []) do
    vault_request(client, "VaultsGetOverview", %{vault_id: vault_id}, opts)
  end

  @doc """
  Gets a vault.

  Options:

    * `:access` - set to `true` to include who can use the vault. Default `false`.
  """
  @spec get(OnePassword.client(), String.t(), keyword()) :: result()
  def get(client, vault_id, opts \\ []) do
    {access, opts} = Keyword.pop(opts, :access, false)
    params = %{vault_id: vault_id, vault_params: %{accessors: access}}
    vault_request(client, "VaultsGet", params, opts)
  end

  @doc """
  Creates a vault. `:title` is required.

  You can also set `:description` and `:allow_admins_access` (true or false).
  """
  @spec create(OnePassword.client(), keyword(), keyword()) :: result()
  def create(client, attrs, opts \\ []) do
    attrs = Keyword.validate!(attrs, [:title, :description, :allow_admins_access])

    params =
      Codec.drop_nils(%{
        title: attrs[:title] || raise(ArgumentError, "a vault needs a :title"),
        description: attrs[:description],
        allowAdminsAccess: attrs[:allow_admins_access]
      })

    vault_request(client, "VaultsCreate", %{params: params}, opts)
  end

  @doc "Changes a vault's `:title` or `:description`. Anything you leave out stays the same."
  @spec update(OnePassword.client(), String.t(), keyword(), keyword()) :: result()
  def update(client, vault_id, attrs, opts \\ []) do
    params = attrs |> Keyword.validate!([:title, :description]) |> Map.new()
    vault_request(client, "VaultsUpdate", %{vault_id: vault_id, params: params}, opts)
  end

  @doc "Deletes a vault and everything in it."
  @spec delete(OnePassword.client(), String.t(), keyword()) :: :ok | {:error, Error.t()}
  def delete(client, vault_id, opts \\ []) do
    Client.command(client, "VaultsDelete", %{vault_id: vault_id}, opts)
  end

  @doc """
  Gives groups access to a vault.

      OnePassword.Vaults.grant_groups(client, vault_id, %{group_id => [:read_items]})
  """
  @spec grant_groups(
          OnePassword.client(),
          String.t(),
          %{String.t() => [Vault.permission()]},
          keyword()
        ) :: :ok | {:error, Error.t()}
  def grant_groups(client, vault_id, groups, opts \\ []) do
    list =
      for {group_id, permissions} <- groups do
        %{groupId: group_id, permissions: Vault.permissions_to_wire(permissions)}
      end

    params = %{vault_id: vault_id, group_permissions_list: list}
    Client.command(client, "VaultsGrantGroupPermissions", params, opts)
  end

  @doc "Replaces the permissions that groups have on a vault."
  @spec update_groups(
          OnePassword.client(),
          String.t(),
          %{String.t() => [Vault.permission()]},
          keyword()
        ) :: :ok | {:error, Error.t()}
  def update_groups(client, vault_id, groups, opts \\ []) do
    list =
      for {group_id, permissions} <- groups do
        %{
          vaultId: vault_id,
          groupId: group_id,
          permissions: Vault.permissions_to_wire(permissions)
        }
      end

    Client.command(client, "VaultsUpdateGroupPermissions", %{group_permissions_list: list}, opts)
  end

  @doc "Removes a group's access to a vault."
  @spec revoke_group(OnePassword.client(), String.t(), String.t(), keyword()) ::
          :ok | {:error, Error.t()}
  def revoke_group(client, vault_id, group_id, opts \\ []) do
    params = %{vault_id: vault_id, group_id: group_id}
    Client.command(client, "VaultsRevokeGroupPermissions", params, opts)
  end

  defp vault_request(client, method, params, opts) do
    with {:ok, vault} <- Client.request(client, method, params, opts) do
      {:ok, Vault.from_wire(vault)}
    end
  end
end
