defmodule OnePassword.Item.Field do
  @moduledoc """
  A field in an item.

    * `:id` - the field's ID. Built-in fields use fixed IDs, such as `"username"`
      and `"password"`.
    * `:title` - the label people see.
    * `:type` - see `t:type/0`.
    * `:value` - the value, always a string.
    * `:section_id` - the section that holds the field. Fields that are not built
      in need one.
    * `:details` - extra data for some types: `{:otp, map}`, `{:ssh_key, map}` or
      `{:address, map}`.

  The value and details are hidden when you inspect the struct.
  """

  import OnePassword.Codec

  @derive {Inspect, except: [:value, :details]}
  @enforce_keys [:id, :title, :type, :value]
  defstruct [:id, :title, :type, :value, :section_id, :details]

  @type type ::
          :text
          | :concealed
          | :credit_card_type
          | :credit_card_number
          | :phone
          | :url
          | :totp
          | :email
          | :reference
          | :ssh_key
          | :menu
          | :month_year
          | :address
          | :date
          | :unsupported
          | String.t()

  @type details ::
          {:otp, %{code: String.t() | nil, error: String.t() | nil}}
          | {:ssh_key,
             %{public_key: String.t(), fingerprint: String.t(), key_type: String.t()} | nil}
          | {:address,
             %{
               street: String.t(),
               city: String.t(),
               country: String.t(),
               zip: String.t(),
               state: String.t()
             }
             | nil}

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          type: type(),
          value: String.t(),
          section_id: String.t() | nil,
          details: details() | nil
        }

  @doc false
  defenum(:type,
    text: "Text",
    concealed: "Concealed",
    credit_card_type: "CreditCardType",
    credit_card_number: "CreditCardNumber",
    phone: "Phone",
    url: "Url",
    totp: "Totp",
    email: "Email",
    reference: "Reference",
    ssh_key: "SshKey",
    menu: "Menu",
    month_year: "MonthYear",
    address: "Address",
    date: "Date",
    unsupported: "Unsupported"
  )

  @doc false
  def from_wire(map) do
    %__MODULE__{
      id: map["id"],
      title: map["title"],
      type: type_from_wire(map["fieldType"]),
      value: map["value"],
      section_id: map["sectionId"],
      details: details_from_wire(map["details"])
    }
  end

  @doc false
  def to_wire(%__MODULE__{} = field) do
    drop_nils(%{
      id: field.id,
      title: field.title,
      fieldType: type_to_wire(field.type),
      value: field.value,
      sectionId: field.section_id,
      details: details_to_wire(field.details)
    })
  end

  defp details_from_wire(nil), do: nil

  defp details_from_wire(%{"type" => "Otp", "content" => otp}),
    do: {:otp, %{code: otp["code"], error: otp["errorMessage"]}}

  defp details_from_wire(%{"type" => "SshKey"} = details) do
    with_content(:ssh_key, details, fn key ->
      %{public_key: key["publicKey"], fingerprint: key["fingerprint"], key_type: key["keyType"]}
    end)
  end

  defp details_from_wire(%{"type" => "Address"} = details) do
    with_content(:address, details, fn address ->
      %{
        street: address["street"],
        city: address["city"],
        country: address["country"],
        zip: address["zip"],
        state: address["state"]
      }
    end)
  end

  defp with_content(tag, details, fun) do
    content = details["content"]
    {tag, content && fun.(content)}
  end

  defp details_to_wire(nil), do: nil

  defp details_to_wire({:otp, otp}),
    do: %{type: "Otp", content: drop_nils(%{code: otp[:code], errorMessage: otp[:error]})}

  defp details_to_wire({:ssh_key, key}) do
    content =
      key &&
        %{publicKey: key.public_key, fingerprint: key.fingerprint, keyType: key.key_type}

    %{type: "SshKey", content: content}
  end

  defp details_to_wire({:address, address}) do
    content = address && Map.take(address, [:street, :city, :country, :zip, :state])
    %{type: "Address", content: content}
  end
end
