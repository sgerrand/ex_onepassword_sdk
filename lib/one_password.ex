defmodule OnePassword do
  @moduledoc """
  An unofficial 1Password client for Elixir.

  It runs the same core that 1Password uses in its own SDKs.

      {:ok, client} =
        OnePassword.start_link(
          auth: {:service_account, fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end},
          integration: {"my_app", "1.0.0"}
        )

      {:ok, password} = OnePassword.Secrets.resolve(client, "op://prod/db/password")

  You can also put it under a supervisor:

      children = [
        {OnePassword,
         name: MyApp.OnePassword,
         auth: {:service_account, fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end}}
      ]

  Under a supervisor, pass the token as a function, as shown. Supervisors log
  their children's options, and a function keeps the token out of those logs.
  """

  @type client :: GenServer.server()

  @doc """
  Signs in and starts a client process.

  Options:

    * `:auth` (required) - `{:service_account, token}`, where `token` is a string
      or a function that returns one.
    * `:integration` - `{name, version}` of your app, sent to 1Password.
    * `:name` - a name for the process.

  Returns `{:error, %OnePassword.Error{}}` if sign-in fails.
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  defdelegate start_link(opts), to: OnePassword.Client

  @doc false
  def child_spec(opts) do
    %{id: Keyword.get(opts, :name, __MODULE__), start: {__MODULE__, :start_link, [opts]}}
  end
end
