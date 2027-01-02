defmodule OnePassword.LiveSharesTest do
  # Needs OP_SERVICE_ACCOUNT_TOKEN and OP_TEST_VAULT_ID. Creates an item with made-up
  # values and one link to it, then deletes the item. The link is for an address at
  # example.com, which nobody can own, and lasts one hour.
  use ExUnit.Case, async: true
  @moduletag :live_shares

  alias OnePassword.{Items, SharePolicy, Shares}

  @recipient "ex-sdk-test@example.com"

  test "reads the policy and creates a link" do
    token = fn -> System.fetch_env!("OP_SERVICE_ACCOUNT_TOKEN") end
    client = start_supervised!({OnePassword, auth: {:service_account, token}})
    vault_id = System.fetch_env!("OP_TEST_VAULT_ID")
    title = "ex-sdk-test-#{System.os_time(:millisecond)}"

    {:ok, item} =
      Items.create(client, vault_id, category: :secure_note, title: title, notes: "made up")

    try do
      {:ok, %SharePolicy{} = policy} = Shares.get_policy(client, item)
      IO.puts("  allowed: #{inspect(policy.allowed_types)}, up to #{inspect(policy.max_expiry)}")

      assert {:ok, [email: @recipient]} =
               Shares.validate_recipients(client, policy, [@recipient])

      {:ok, link} =
        Shares.create(client, item,
          recipients: [@recipient],
          expires_after: :one_hour,
          one_time: true
        )

      # A boolean, so that a failure does not print the link.
      %URI{scheme: scheme, host: host} = URI.parse(link)
      link? = scheme == "https" and String.contains?(host, "1password")
      assert link?
    after
      assert :ok = Items.delete(client, vault_id, item.id)
    end
  end
end
