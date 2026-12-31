defmodule OnePassword.Client do
  @moduledoc false
  # Owns one signed-in client in the core. Calls run one at a time, because the
  # core is single threaded.
  use GenServer

  alias OnePassword.{Codec, Core, Error}

  # A little longer than the 60 second limit inside the NIF.
  @default_timeout 65_000

  @enforce_keys [:module, :core, :client_id]
  defstruct [:module, :core, :client_id]

  def start_link(opts) do
    {server_opts, opts} = Keyword.split(opts, [:name])

    opts =
      opts
      |> Codec.validate_attrs!([:auth, integration: {"Unknown", "Unknown"}, core: Core.Wasm])
      |> Keyword.update(:auth, nil, &hide_token/1)

    GenServer.start_link(__MODULE__, opts, server_opts)
  end

  def request(client, method, params, opts) do
    [timeout: timeout] = Keyword.validate!(opts, timeout: @default_timeout)

    # If the call times out, the exit message prints the request. Params can hold
    # secrets, and a function prints as `#Function<...>`.
    GenServer.call(client, {:request, method, fn -> params end}, timeout)
  end

  @doc "Same as `request/4`, for methods with no useful reply."
  def command(client, method, params, opts) do
    with {:ok, _} <- request(client, method, params, opts), do: :ok
  end

  @impl true
  def init(opts) do
    # Needed for terminate/2 to run when the supervisor stops us.
    Process.flag(:trap_exit, true)
    module = opts[:core]

    with {:ok, token} <- fetch_token(opts[:auth]),
         {:ok, core} <- new_core(module),
         config = JSON.encode!(config(token, opts[:integration])),
         {:ok, client_id} <- core |> module.init_client(config) |> Core.decode() do
      {:ok, %__MODULE__{module: module, core: core, client_id: client_id}}
    else
      {:error, %Error{} = error} -> {:stop, error}
    end
  end

  @impl true
  def handle_call({:request, method, params}, _from, state) do
    {:reply, Core.request(state.module, state.core, state.client_id, method, params.()), state}
  end

  @impl true
  def terminate(_reason, state) do
    state.module.release_client(state.core, JSON.encode!(state.client_id))
  end

  # Keep replies out of :sys output.
  @impl true
  def format_status(status) do
    Map.new(status, fn
      {:log, _log} -> {:log, []}
      other -> other
    end)
  end

  # A function prints as `#Function<...>`, so the token stays out of logs.
  defp hide_token({:service_account, token}) when is_binary(token),
    do: {:service_account, fn -> token end}

  defp hide_token(auth), do: auth

  defp fetch_token({:service_account, fun}) when is_function(fun, 0) do
    case fun.() do
      token when is_binary(token) and token != "" -> {:ok, token}
      _other -> config_error("the service account token must be a non-empty string")
    end
  end

  defp fetch_token(_auth) do
    config_error(":auth must be {:service_account, token} or {:service_account, fun}")
  end

  defp config_error(message), do: {:error, %Error{type: :invalid_configuration, message: message}}

  defp new_core(module) do
    with {:error, reason} <- module.new() do
      {:error, %Error{type: :internal, message: "could not load the core: #{reason}"}}
    end
  end

  defp config(token, {name, version}) do
    {_family, os} = :os.type()

    %{
      serviceAccountToken: token,
      programmingLanguage: "Elixir",
      sdkVersion: sdk_version(),
      integrationName: name,
      integrationVersion: version,
      requestLibraryName: "extism",
      requestLibraryVersion: "1",
      os: to_string(os),
      osVersion: "0.0.0",
      architecture: architecture()
    }
  end

  # 1Password's format: major, minor and patch as two digits each, then a build
  # number, without the leading zero. "0.1.0" becomes "0010001".
  @version Version.parse!(Mix.Project.config()[:version])
  defp sdk_version do
    pad = &String.pad_leading(Integer.to_string(&1), 2, "0")
    "#{@version.major}#{pad.(@version.minor)}#{pad.(@version.patch)}01"
  end

  defp architecture do
    case :erlang.system_info(:system_architecture) |> to_string() |> String.split("-") |> hd() do
      "aarch64" -> "arm64"
      "x86_64" -> "amd64"
      other -> other
    end
  end
end
