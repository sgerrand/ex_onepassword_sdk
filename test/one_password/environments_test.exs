defmodule OnePassword.EnvironmentsTest do
  use ExUnit.Case, async: true

  alias OnePassword.{Environment, Environments, StubCore}
  alias OnePassword.Environment.Secret

  setup do
    %{client: start_supervised!({OnePassword, StubCore.client_opts()})}
  end

  defp sent_params do
    assert_received {:invoke, %{"parameters" => %{"parameters" => params}}}
    params
  end

  test "decodes Environments", %{client: client} do
    assert {:ok, [%Environment{id: "e1", name: "my-app", content_version: 4} = environment]} =
             Environments.list(client)

    assert environment.created_at == ~U[2026-01-02 03:04:05Z]
    assert {:ok, ^environment} = Environments.get(client, "my-app")
  end

  test "asks for concealed values only when told to", %{client: client} do
    assert {:ok, [%Secret{name: "KEY", concealed: true}]} =
             Environments.list_secrets(client, "my-app")

    assert %{"reveal" => false} = sent_params()

    assert {:ok, [%Secret{value: "s3cret-value"} = secret]} =
             Environments.list_secrets(client, "my-app", reveal: true)

    assert %{"reveal" => true} = sent_params()
    refute inspect(secret) =~ "s3cret"

    assert {:ok, %Secret{value: "s3cret-value"}} =
             Environments.get_secret(client, "my-app", "KEY", reveal: true)

    assert %{"reveal" => true, "secret_name" => "KEY"} = sent_params()
  end

  test "update sends only what changes", %{client: client} do
    assert {:ok, %Secret{}} =
             Environments.update_secret(client, "my-app", "KEY", concealed: false)

    assert sent_params()["input"] == %{"concealed" => false}
  end

  test "bad input raises without printing the value", %{client: client} do
    for attrs <- [[value: "s3cret"], [name: "A", value: "s3cret", concealled: true]] do
      error =
        assert_raise ArgumentError, fn -> Environments.create_secret(client, "my-app", attrs) end

      refute Exception.message(error) =~ "s3cret"
    end

    refute_received {:invoke, _}
  end

  test "delete returns :ok", %{client: client} do
    assert :ok = Environments.delete(client, "my-app")
    assert :ok = Environments.delete_secret(client, "my-app", "KEY")
  end
end
