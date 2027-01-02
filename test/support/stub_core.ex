defmodule OnePassword.StubCore do
  @moduledoc false
  # Sends every call to the test process and replies with canned JSON.
  # The test process is found through the integration name.
  @behaviour OnePassword.Core

  alias OnePassword.Fixtures

  @doc "Options that connect a client to this stub and to the calling test."
  def client_opts do
    me = self() |> :erlang.pid_to_list() |> to_string()
    [auth: {:service_account, "s3cret-token"}, integration: {me, "1.2.3"}, core: __MODULE__]
  end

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
      "op://v/i/offline" -> {:error, ~s({"name":"ConnectionFailed","message":"no route"})}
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

  defp reply(%{"name" => "ItemsList"}), do: ok([Fixtures.overview()])
  defp reply(%{"name" => "ItemsGet"}), do: ok(Fixtures.item())
  # Echoes the item, to show that nothing is lost on the way through.
  defp reply(%{"name" => "ItemsPut", "parameters" => %{"item" => item}}), do: ok(item)

  defp reply(%{"name" => name}) when name in ["ItemsGetAll", "ItemsCreateAll"] do
    ok(%{
      individualResponses: [
        %{content: Fixtures.item()},
        %{error: %{type: "itemNotFound"}},
        %{error: %{type: "itemValidationError", message: "no title"}}
      ]
    })
  end

  defp reply(%{"name" => "ItemsDeleteAll"}) do
    ok(%{
      individualResponses: %{
        "i1" => %{content: nil},
        "i2" => %{content: %{}},
        "i3" => %{error: %{type: "itemStatusPermissionError"}}
      }
    })
  end

  defp reply(%{"name" => "ItemsCreate"}) do
    Process.sleep(200)
    ok(Fixtures.item())
  end

  defp reply(%{"name" => name}) when name in ["ItemsDelete", "ItemsArchive"], do: {:ok, "null"}

  defp reply(%{"name" => "ItemsFilesRead", "parameters" => %{"attr" => %{"id" => id}}}) do
    case id do
      "f1" -> ok(Base.encode64(<<0, 255, 1>>))
      "d1" -> ok([0, 255, 1])
      "bad-text" -> ok("s3cret%")
      "bad-list" -> ok([256, "s3cret"])
    end
  end

  defp reply(%{"name" => "ItemsFiles" <> _, "parameters" => %{"item" => item}}), do: ok(item)
  defp reply(%{"name" => "ItemsSharesGetAccountPolicy"}), do: ok(Fixtures.share_policy())
  defp reply(%{"name" => "ItemsSharesCreate"}), do: ok("https://share.test/s3cret")

  defp reply(%{"name" => "ItemsSharesValidateRecipients", "parameters" => params}) do
    if "refused" in params["recipients"] do
      {:error, ~s({"name":"ItemShare","message":"not a valid recipient"})}
    else
      ok(
        for recipient <- params["recipients"], recipient != "dropped" do
          if recipient =~ "@",
            do: %{type: "Email", parameters: %{email: recipient}},
            else: %{type: "Domain", parameters: %{domain: recipient}}
        end
      )
    end
  end

  defp reply(%{"name" => "VaultsList"}), do: ok([Fixtures.vault_overview()])

  defp reply(%{"name" => "VaultsGet"}) do
    access = [
      %{vaultUuid: "v1", accessorType: "group", accessorUuid: "g1", permissions: 32 + 128}
    ]

    ok(Map.put(Fixtures.vault(), "access", access))
  end

  defp reply(%{"name" => "GroupsGet", "parameters" => %{"group_params" => params}}) do
    access = [
      %{vaultUuid: "v1", accessorType: "group", accessorUuid: "g1", permissions: 32}
    ]

    if params["vaultPermissions"],
      do: ok(Map.put(Fixtures.group(), "vaultAccess", access)),
      else: ok(Fixtures.group())
  end

  defp reply(%{"name" => "EnvironmentsList"}), do: ok([Fixtures.environment()])
  defp reply(%{"name" => "EnvironmentsGet"}), do: ok(Fixtures.environment())

  defp reply(%{"name" => "EnvironmentsListSecrets", "parameters" => params}),
    do: ok([Fixtures.environment_secret(params["reveal"])])

  defp reply(%{"name" => "EnvironmentsGetSecret", "parameters" => params}),
    do: ok(Fixtures.environment_secret(params["reveal"]))

  defp reply(%{"name" => "EnvironmentsEditSecret"}), do: ok(Fixtures.environment_secret(false))

  defp reply(%{"name" => name}) when name in ["EnvironmentsDelete", "EnvironmentsDeleteSecret"],
    do: {:ok, "null"}

  defp ok(value), do: {:ok, JSON.encode!(value)}
end
