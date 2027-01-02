defmodule OnePassword.SharesTest do
  use ExUnit.Case, async: true

  alias OnePassword.{Error, Fixtures, Item, SharePolicy, Shares, StubCore}

  setup do
    client = start_supervised!({OnePassword, StubCore.client_opts()})
    %{client: client, item: Item.from_wire(Fixtures.item())}
  end

  defp assert_sent(name) do
    assert_received {:invoke, %{"parameters" => %{"name" => ^name, "parameters" => sent}}}
    sent
  end

  test "get_policy decodes the rules", %{client: client, item: item} do
    assert {:ok, %SharePolicy{} = policy} = Shares.get_policy(client, item)
    assert assert_sent("ItemsSharesGetAccountPolicy") == %{"vault_id" => "v1", "item_id" => "i1"}

    assert %{max_expiry: :thirty_days, default_expiry: :seven_days, max_views: nil} = policy
    assert policy.allowed_types == [:authenticated, :public]
    assert policy.allowed_recipient_types == [:email, :domain]

    assert policy.files == %{
             allowed: true,
             max_size: 1000,
             max_expiry: :one_day,
             default_expiry: nil,
             max_views: 3,
             allowed_types: [:authenticated],
             allowed_recipient_types: nil
           }
  end

  test "create checks the recipients, then sends them", %{client: client, item: item} do
    assert {:ok, "https://share.test/s3cret"} =
             Shares.create(client, item,
               recipients: ["a@example.com", "example.org"],
               expires_after: :one_hour,
               one_time: true
             )

    assert assert_sent("ItemsSharesValidateRecipients") == %{
             "policy" => Fixtures.share_policy(),
             "recipients" => ["a@example.com", "example.org"]
           }

    # The policy goes back just as it came.
    assert assert_sent("ItemsSharesCreate") == %{
             "item" => Fixtures.item(),
             "policy" => Fixtures.share_policy(),
             "params" => %{
               "recipients" => [
                 %{"type" => "Email", "parameters" => %{"email" => "a@example.com"}},
                 %{"type" => "Domain", "parameters" => %{"domain" => "example.org"}}
               ],
               "expireAfter" => "OneHour",
               "oneTimeOnly" => true
             }
           }
  end

  test "create makes a public link only when asked to", %{client: client, item: item} do
    policy = SharePolicy.from_wire(Fixtures.share_policy())
    assert {:ok, _link} = Shares.create(client, item, recipients: :anyone, policy: policy)
    assert assert_sent("ItemsSharesCreate")["params"] == %{"oneTimeOnly" => false}
    refute_received {:invoke, _}

    for attrs <- [[], [recipients: nil], [recipients: []], [recipients: [nil]]] do
      assert_raise ArgumentError, ~r/:recipients/, fn -> Shares.create(client, item, attrs) end
    end

    assert_raise ArgumentError, ~r/unknown duration/, fn ->
      Shares.create(client, item, recipients: ["a@example.com"], expires_after: :forever)
    end

    refute_received {:invoke, _}
  end

  test "create stops if a recipient is not accepted", %{client: client, item: item} do
    for bad <- ["refused", "dropped"] do
      assert {:error, %Error{}} = Shares.create(client, item, recipients: ["a@example.com", bad])
    end

    refute_received {:invoke, %{"parameters" => %{"name" => "ItemsSharesCreate"}}}
  end
end
