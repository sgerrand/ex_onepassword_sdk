defmodule OnePassword.Core.Native do
  @moduledoc false
  use Rustler, otp_app: :onepassword, crate: "onepassword_nif"

  def new, do: :erlang.nif_error(:nif_not_loaded)
  def call(_core, _function, _input), do: :erlang.nif_error(:nif_not_loaded)
end
