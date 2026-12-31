defmodule OnePassword.ContractCore do
  @moduledoc false
  # The real core with a fake sign-in. The core checks the shape of a request
  # before it checks the client ID, so "invalid client id" means that the shape
  # was right. Nothing contacts 1Password.
  @behaviour OnePassword.Core

  alias OnePassword.Core.Wasm

  @impl true
  defdelegate new, to: Wasm
  @impl true
  def init_client(_core, _config), do: {:ok, "0"}
  @impl true
  defdelegate invoke(core, request), to: Wasm
  @impl true
  def release_client(_core, _id), do: {:ok, ""}
end
