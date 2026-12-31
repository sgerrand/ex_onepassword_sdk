defmodule OnePassword.Core do
  @moduledoc false
  # The contract with the 1Password SDK core. Input and output are JSON strings.
  # Errors from the core are JSON too: `{"name": ..., "message": ...}`.

  @type t :: term()

  @callback new() :: {:ok, t()} | {:error, String.t()}
  @callback init_client(t(), config :: String.t()) :: {:ok, String.t()} | {:error, String.t()}
  @callback invoke(t(), request :: String.t()) :: {:ok, String.t()} | {:error, String.t()}
  @callback release_client(t(), client_id :: String.t()) ::
              {:ok, String.t()} | {:error, String.t()}

  alias OnePassword.Error

  # The core can fail badly on messages over about 64 MB. The official SDKs stop at 50 MB.
  @message_limit 50 * 1024 * 1024

  @doc "Runs a named method and decodes the result. `client_id` is nil for methods that need no login."
  def request(module, core, client_id, method, params) do
    invocation = %{parameters: %{name: method, parameters: params}}
    invocation = if client_id, do: Map.put(invocation, :clientId, client_id), else: invocation
    json = JSON.encode!(%{invocation: invocation})

    if byte_size(json) > @message_limit do
      {:error,
       %Error{type: :message_too_large, message: "request is over #{@message_limit} bytes"}}
    else
      core |> module.invoke(json) |> decode()
    end
  end

  @doc "Turns a raw core reply into `{:ok, term}` or `{:error, %OnePassword.Error{}}`."
  def decode({:ok, ""}), do: {:ok, nil}

  def decode({:ok, json}) do
    case JSON.decode(json) do
      {:ok, value} ->
        {:ok, value}

      # Leave the reply out of the error: it may hold a secret.
      {:error, _reason} ->
        {:error, %Error{type: :internal, message: "the 1Password core sent invalid JSON"}}
    end
  end

  def decode({:error, raw}), do: {:error, Error.from_core(raw)}
end
