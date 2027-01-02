defmodule OnePassword.Fixtures do
  @moduledoc false
  # Core replies, as decoded JSON. Shapes follow types.go in onepassword-sdk-go.

  def item do
    %{
      "id" => "i1",
      "title" => "Database",
      "category" => "Login",
      "vaultId" => "v1",
      "version" => 3,
      "notes" => "s3cret-note",
      "tags" => ["prod"],
      "createdAt" => "2026-01-02T03:04:05Z",
      "updatedAt" => "2026-02-03T04:05:06.123456Z",
      "sections" => [%{"id" => "s1", "title" => "More"}],
      "websites" => [
        %{"url" => "https://a.test", "label" => "site", "autofillBehavior" => "ExactDomain"}
      ],
      "files" => [
        %{
          "attributes" => %{"id" => "f1", "name" => "a.txt", "size" => 9},
          "sectionId" => "s1",
          "fieldId" => "file"
        }
      ],
      "document" => %{"id" => "d1", "name" => "d.pdf", "size" => 10},
      "fields" => [
        field("password", "Concealed", "s3cret-value"),
        field("otp", "Totp", "otpauth://s3cret", %{
          "type" => "Otp",
          "content" => %{"code" => "s3cret-code"}
        }),
        field("key", "SshKey", "s3cret-key", %{
          "type" => "SshKey",
          "content" => %{"publicKey" => "pub", "fingerprint" => "fp", "keyType" => "Ed25519"}
        }),
        field("addr", "Address", "", %{
          "type" => "Address",
          "content" => %{
            "street" => "1 St",
            "city" => "C",
            "country" => "au",
            "zip" => "1",
            "state" => "S"
          }
        }),
        field("future", "BrandNewType", "x")
      ]
    }
  end

  def overview do
    item()
    |> Map.take(~w(id title category vaultId websites tags createdAt updatedAt))
    |> Map.put("state", "archived")
  end

  def share_policy do
    %{
      "maxExpiry" => "ThirtyDays",
      "defaultExpiry" => "SevenDays",
      "allowedTypes" => ["Authenticated", "Public"],
      "allowedRecipientTypes" => ["Email", "Domain"],
      "files" => %{
        "allowed" => true,
        "maxSize" => 1000,
        "maxExpiry" => "OneDay",
        "maxViews" => 3,
        "allowedTypes" => ["Authenticated"]
      }
    }
  end

  def vault do
    %{
      "id" => "v1",
      "title" => "Prod",
      "description" => "d",
      "vaultType" => "userCreated",
      "activeItemCount" => 2,
      "contentVersion" => 5,
      "attributeVersion" => 1
    }
  end

  def vault_overview do
    Map.merge(vault(), %{
      "createdAt" => "2026-01-02T03:04:05Z",
      "updatedAt" => "2026-01-02T03:04:05Z"
    })
  end

  def group do
    %{
      "id" => "g1",
      "title" => "Ops",
      "description" => "d",
      "groupType" => "userDefined",
      "state" => "active"
    }
  end

  def environment do
    %{
      "id" => "e1",
      "name" => "my-app",
      "contentVersion" => 4,
      "createdAt" => "2026-01-02T03:04:05Z",
      "updatedAt" => "2026-01-02T03:04:05Z"
    }
  end

  def environment_secret(revealed?) do
    value = if revealed?, do: "s3cret-value", else: ""
    %{"name" => "KEY", "value" => value, "concealed" => true}
  end

  defp field(id, type, value, details \\ nil) do
    field = %{
      "id" => id,
      "title" => id,
      "fieldType" => type,
      "value" => value,
      "sectionId" => "s1"
    }

    if details, do: Map.put(field, "details", details), else: field
  end
end
