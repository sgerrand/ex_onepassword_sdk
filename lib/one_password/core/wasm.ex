defmodule OnePassword.Core.Wasm do
  @moduledoc false
  @behaviour OnePassword.Core

  alias OnePassword.Core.Native

  @impl true
  def new, do: Native.new()

  @impl true
  def init_client(core, config), do: Native.call(core, "init_client", config)

  @impl true
  def invoke(core, request), do: Native.call(core, "invoke", request)

  @impl true
  def release_client(core, client_id), do: Native.call(core, "release_client", client_id)
end
