defmodule OnePassword.Groups do
  @moduledoc """
  Read groups.

  To set what a group can do with a vault, see `OnePassword.Vaults`.
  """

  alias OnePassword.{Client, Error, Group}

  @doc """
  Gets a group by its ID.

  Options:

    * `:vault_access` - set to `true` to include the vaults the group can use.
      Default `false`.
    * `:timeout` - in milliseconds.
  """
  @spec get(OnePassword.client(), String.t(), keyword()) ::
          {:ok, Group.t()} | {:error, Error.t()}
  def get(client, group_id, opts \\ []) do
    {vault_access, opts} = Keyword.pop(opts, :vault_access, false)
    params = %{group_id: group_id, group_params: %{vaultPermissions: vault_access}}

    with {:ok, group} <- Client.request(client, "GroupsGet", params, opts) do
      {:ok, Group.from_wire(group)}
    end
  end
end
