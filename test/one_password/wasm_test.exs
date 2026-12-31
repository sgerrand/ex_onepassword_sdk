defmodule OnePassword.WasmTest do
  # Runs the real core. Nothing here contacts 1Password.
  use ExUnit.Case, async: true
  doctest OnePassword.Secrets

  import ExUnit.CaptureLog
  alias OnePassword.{Error, Secrets}

  test "rejects a malformed reference" do
    assert {:error, %Error{type: :invalid_reference, message: message}} =
             Secrets.validate_reference("nope")

    assert message =~ "op://"
  end

  test "generates passwords" do
    assert {:ok, first} = Secrets.generate_password()
    assert {:ok, second} = Secrets.generate_password()
    assert String.length(first) == 20
    assert first != second

    assert {:ok, plain} =
             Secrets.generate_password({:random, length: 30, digits: false, symbols: false})

    assert plain =~ ~r/^[A-Za-z]{30}$/
    assert {:ok, pin} = Secrets.generate_password({:pin, length: 8})
    assert pin =~ ~r/^\d{8}$/
  end

  test "works from many processes at once" do
    results =
      1..50
      # The first call compiles the core, which can take over 5 seconds on a small machine.
      |> Task.async_stream(fn _ -> Secrets.generate_password() end,
        max_concurrency: 16,
        timeout: 60_000
      )
      |> Enum.map(fn {:ok, {:ok, password}} -> password end)

    assert length(Enum.uniq(results)) == 50
  end

  test "a token that cannot be read has its own error type" do
    Process.flag(:trap_exit, true)
    token = "ops_" <> Base.url_encode64("{}", padding: false)

    assert {:error, %Error{type: :invalid_token}} =
             OnePassword.start_link(auth: {:service_account, token})
  end

  test "a bad token fails to start and is not leaked" do
    Process.flag(:trap_exit, true)

    log =
      capture_log(fn ->
        assert {:error, %Error{type: :invalid_configuration} = error} =
                 OnePassword.start_link(auth: {:service_account, "s3cret-token"})

        refute inspect(error) =~ "s3cret-token"
      end)

    refute log =~ "s3cret-token"
  end
end
