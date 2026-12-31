defmodule OnePassword.ClientTest do
  use ExUnit.Case, async: true

  alias OnePassword.{Error, ResolvedReference, Secrets, StubCore}

  defp start(opts \\ []) do
    start_supervised!({OnePassword, Keyword.merge(StubCore.client_opts(), opts)})
  end

  test "signs in with the token and SDK details" do
    start()
    assert_received {:init_client, config}

    assert %{
             "serviceAccountToken" => "s3cret-token",
             "programmingLanguage" => "Elixir",
             "integrationVersion" => "1.2.3"
           } = config

    # Two digits each for minor and patch, then the build number.
    version = Version.parse!(Mix.Project.config()[:version])
    expected = [version.major, version.minor, version.patch]

    assert config["sdkVersion"] ==
             expected |> then(&:io_lib.format("~b~2..0b~2..0b01", &1)) |> to_string()
  end

  test "accepts a function that returns the token" do
    start(auth: {:service_account, fn -> "from-fun" end})
    assert_received {:init_client, %{"serviceAccountToken" => "from-fun"}}
  end

  test "sends the client id with each request" do
    client = start()
    assert {:ok, "hunter2"} = Secrets.resolve(client, "op://v/i/ok")
    assert_received {:invoke, %{"clientId" => 7, "parameters" => %{"name" => "SecretsResolve"}}}
  end

  test "works by name" do
    start(name: __MODULE__.Named)
    assert Secrets.resolve!(__MODULE__.Named, "op://v/i/ok") == "hunter2"
  end

  test "maps core errors" do
    client = start()

    assert {:error, %Error{type: :rate_limit_exceeded, message: "slow down"}} =
             Secrets.resolve(client, "op://v/i/limited")

    assert {:error, %Error{type: :other, name: "BrandNew"}} =
             Secrets.resolve(client, "op://v/i/new")

    assert {:error, %Error{type: :connection_failed, message: "no route"}} =
             Secrets.resolve(client, "op://v/i/offline")

    assert {:error, %Error{type: :internal, message: "wasm trap"}} =
             Secrets.resolve(client, "op://v/i/trap")

    assert_raise Error, "slow down", fn -> Secrets.resolve!(client, "op://v/i/limited") end
  end

  test "keeps an unreadable reply out of the error" do
    assert {:error, %Error{type: :internal} = error} =
             Secrets.resolve(start(), "op://v/i/garbled")

    refute inspect(error) =~ "hunter2"
  end

  test "resolve_all gives a result per reference" do
    assert {:ok, results} = Secrets.resolve_all(start(), ["op://v/i/ok", "op://v/i/no"])

    assert {:ok, %ResolvedReference{secret: "hunter2", item_id: "i1", vault_id: "v1"} = found} =
             results["op://v/i/ok"]

    refute inspect(found) =~ "hunter2"
    assert {:error, %Error{type: :item_not_found}} = results["op://v/i/no"]

    assert {:error, %Error{type: :invalid_reference, message: "too short"}} =
             results["op://bad"]

    assert {:error, %Error{type: :other, name: "somethingNew"}} = results["op://v/i/odd"]
  end

  test "releases the client on shutdown" do
    start()
    stop_supervised!(OnePassword)
    assert_received {:release_client, "7"}
  end

  test "process state does not hold the token" do
    client = start()
    refute inspect(:sys.get_state(client), limit: :infinity) =~ "s3cret-token"
    refute inspect(:sys.get_status(client), limit: :infinity) =~ "s3cret-token"
  end

  test "a timeout does not print the request" do
    client = start()

    reason =
      catch_exit(
        OnePassword.Items.create(
          client,
          "v1",
          [category: :login, title: "t", notes: "s3cret-note"],
          timeout: 10
        )
      )

    assert {:timeout, _call} = reason
    refute Exception.format_exit(reason) =~ "s3cret-note"
  end

  test "a mistyped option does not print the token" do
    error =
      assert_raise ArgumentError, fn ->
        OnePassword.start_link(auth: {:service_account, "s3cret-token"}, integratoin: {"a", "1"})
      end

    assert Exception.message(error) =~ "integratoin"
    refute Exception.message(error) =~ "s3cret-token"
  end

  test "rejects unknown options" do
    assert_raise ArgumentError, fn -> Secrets.resolve(start(), "op://v/i/ok", timout: 1) end
  end

  test "rejects missing or empty auth" do
    Process.flag(:trap_exit, true)

    for auth <- [nil, {:service_account, ""}, {:service_account, fn -> nil end}, :desktop] do
      assert {:error, %Error{type: :invalid_configuration}} =
               OnePassword.start_link(auth: auth, core: StubCore)
    end
  end
end
