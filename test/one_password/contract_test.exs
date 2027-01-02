defmodule OnePassword.ContractTest do
  use ExUnit.Case, async: true

  alias OnePassword.{
    Client,
    ContractCore,
    Environments,
    Error,
    Files,
    Fixtures,
    Groups,
    Items,
    Secrets,
    SharePolicy,
    Shares,
    Vaults
  }

  alias OnePassword.Item.{Field, Section, Website}

  setup_all do
    client = start_supervised!({OnePassword, auth: {:service_account, "x"}, core: ContractCore})
    %{client: client}
  end

  defp assert_accepted(result) do
    assert {:error, %Error{name: "Internal", message: message}} = result
    assert message =~ "invalid client id"
  end

  test "the core rejects a wrong shape, so these tests mean something", %{client: client} do
    for {method, params} <- [{"ItemsGet", %{vault_id: "v"}}, {"NoSuchMethod", %{}}] do
      assert {:error, %Error{type: :internal, name: nil, message: message}} =
               Client.request(client, method, params, [])

      assert message =~ "did not match"
    end
  end

  test "secrets", %{client: client} do
    assert_accepted(Secrets.resolve(client, "op://v/i/f"))
    assert_accepted(Secrets.resolve_all(client, ["op://v/i/f"]))
  end

  test "items", %{client: client} do
    attrs = [
      category: :login,
      title: "t",
      notes: "n",
      tags: ["a"],
      fields: [
        %Field{id: "password", title: "password", type: :concealed, value: "x"},
        %Field{
          id: "home",
          title: "home",
          type: :address,
          value: "",
          section_id: "s",
          details: {:address, %{street: "1", city: "c", country: "au", zip: "1", state: "s"}}
        }
      ],
      sections: [%Section{id: "s", title: "S"}],
      websites: [%Website{url: "https://example.com", autofill: :never}]
    ]

    for state <- [:active, :archived, :all] do
      assert_accepted(Items.list(client, "v", state: state))
    end

    assert_accepted(Items.get(client, "v", "i"))
    assert_accepted(Items.get_all(client, "v", ["i"]))
    assert_accepted(Items.create(client, "v", attrs))
    assert_accepted(Items.create(client, "v", category: :secure_note, title: "t"))
    assert_accepted(Items.create_all(client, "v", [attrs]))
    assert_accepted(Items.update(client, OnePassword.Item.from_wire(Fixtures.item())))
    assert_accepted(Items.archive(client, "v", "i"))
    assert_accepted(Items.delete(client, "v", "i"))
    assert_accepted(Items.delete_all(client, "v", ["i"]))
  end

  test "files", %{client: client} do
    item = OnePassword.Item.from_wire(Fixtures.item())
    document = [name: "a", content: <<0, 255>>]
    file = document ++ [section_id: "s", field_id: "f"]

    assert_accepted(Files.read(client, item, hd(item.files)))
    assert_accepted(Files.read(client, item, item.document))
    assert_accepted(Files.attach(client, item, file))
    assert_accepted(Files.delete(client, item, hd(item.files)))
    assert_accepted(Files.replace_document(client, item, document))

    assert_accepted(
      Items.create(client, "v",
        category: :document,
        title: "t",
        document: document,
        files: [file]
      )
    )
  end

  test "shares", %{client: client} do
    item = OnePassword.Item.from_wire(Fixtures.item())
    policy = SharePolicy.from_wire(Fixtures.share_policy())

    assert_accepted(Shares.get_policy(client, item))
    assert_accepted(Shares.validate_recipients(client, policy, ["a@example.com"]))
    assert_accepted(Shares.create(client, item, recipients: :anyone, policy: policy))

    # With named recipients, create/4 stops at the check before it, so build this one.
    for recipient <- [email: "a@example.com", domain: "example.com"],
        duration <- [:one_hour, :one_day, :seven_days, :fourteen_days, :thirty_days] do
      share = %{
        recipients: [Shares.recipient_to_wire(recipient)],
        expireAfter: SharePolicy.duration_to_wire(duration),
        oneTimeOnly: true
      }

      params = %{
        item: Fixtures.item(),
        policy: SharePolicy.to_wire(policy),
        params: share
      }

      assert_accepted(Client.request(client, "ItemsSharesCreate", params, []))
    end
  end

  test "vaults", %{client: client} do
    assert_accepted(Vaults.list(client))
    assert_accepted(Vaults.get_overview(client, "v"))
    assert_accepted(Vaults.get(client, "v"))
    assert_accepted(Vaults.get(client, "v", access: true))
    assert_accepted(Vaults.create(client, title: "t"))

    assert_accepted(
      Vaults.create(client, title: "t", description: "d", allow_admins_access: false)
    )

    assert_accepted(Vaults.update(client, "v", title: "t"))
    assert_accepted(Vaults.delete(client, "v"))
    assert_accepted(Vaults.grant_groups(client, "v", %{"g" => [:read_items]}))
    assert_accepted(Vaults.update_groups(client, "v", %{"g" => [:read_items]}))
    assert_accepted(Vaults.revoke_group(client, "v", "g"))
  end

  test "groups", %{client: client} do
    assert_accepted(Groups.get(client, "g"))
    assert_accepted(Groups.get(client, "g", vault_access: true))
  end

  test "environments", %{client: client} do
    assert_accepted(Environments.list(client))
    assert_accepted(Environments.get(client, "e"))
    assert_accepted(Environments.create(client, "e"))
    assert_accepted(Environments.rename(client, "e", "f"))
    assert_accepted(Environments.delete(client, "e"))
    assert_accepted(Environments.list_secrets(client, "e"))
    assert_accepted(Environments.get_secret(client, "e", "K", reveal: true))
    assert_accepted(Environments.create_secret(client, "e", name: "K"))

    assert_accepted(
      Environments.create_secret(client, "e", name: "K", value: "v", concealed: false)
    )

    assert_accepted(Environments.update_secret(client, "e", "K", value: "v"))
    assert_accepted(Environments.delete_secret(client, "e", "K"))
  end
end
