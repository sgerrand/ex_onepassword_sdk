defmodule OnePassword.LiveTest do
  # Needs OP_SERVICE_ACCOUNT_TOKEN and OP_TEST_SECRET_REF. Only reads.
  # Asserts on booleans so that a failure never prints a secret.
  use ExUnit.Case, async: true
  @moduletag :live

  alias OnePassword.{Error, Secrets}

  setup_all do
    token = fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end
    client = start_supervised!({OnePassword, auth: {:service_account, token}})
    %{client: client, reference: System.fetch_env!("OP_TEST_SECRET_REF")}
  end

  test "resolves a secret", %{client: client, reference: reference} do
    secret = Secrets.resolve!(client, reference)
    assert byte_size(secret) > 0

    assert {:ok, %{^reference => {:ok, resolved}}} = Secrets.resolve_all(client, [reference])
    same? = resolved.secret == secret
    assert same?
  end

  test "reports a missing vault", %{client: client} do
    reference = "op://no-such-vault-ex-sdk/item/field"
    assert {:error, %Error{}} = Secrets.resolve(client, reference)

    assert {:ok, %{^reference => {:error, %Error{type: :vault_not_found}}}} =
             Secrets.resolve_all(client, [reference])
  end
end
