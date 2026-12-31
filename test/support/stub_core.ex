defmodule OnePassword.StubCore do
  @moduledoc false
  # Sends every call to the test process and replies with canned JSON.
  # The test process is found through the integration name.
  @behaviour OnePassword.Core

  @impl true
  def new, do: Agent.start_link(fn -> nil end)

  @impl true
  def init_client(core, json) do
    config = JSON.decode!(json)
    test = config["integrationName"] |> String.to_charlist() |> :erlang.list_to_pid()
    Agent.update(core, fn _ -> test end)
    send(test, {:init_client, config})
    {:ok, "7"}
  end

  @impl true
  def invoke(core, json) do
    %{"invocation" => invocation} = JSON.decode!(json)
    send(Agent.get(core, & &1), {:invoke, invocation})
    reply(invocation["parameters"])
  end

  @impl true
  def release_client(core, id) do
    send(Agent.get(core, & &1), {:release_client, id})
    {:ok, ""}
  end

  defp reply(%{"name" => "SecretsResolve", "parameters" => %{"secret_reference" => ref}}) do
    case ref do
      "op://v/i/ok" -> {:ok, ~s("hunter2")}
      "op://v/i/limited" -> {:error, ~s({"name":"RateLimitExceeded","message":"slow down"})}
      "op://v/i/new" -> {:error, ~s({"name":"BrandNew","message":"hm"})}
      "op://v/i/trap" -> {:error, "wasm trap"}
      "op://v/i/garbled" -> {:ok, "hunter2"}
    end
  end

  defp reply(%{"name" => "SecretsResolveAll"}) do
    {:ok,
     JSON.encode!(%{
       individualResponses: %{
         "op://v/i/ok" => %{content: %{secret: "hunter2", itemId: "i1", vaultId: "v1"}},
         "op://v/i/no" => %{error: %{type: "itemNotFound"}},
         "op://bad" => %{error: %{type: "parsing", message: "too short"}},
         "op://v/i/odd" => %{error: %{type: "somethingNew"}}
       }
     })}
  end
end
