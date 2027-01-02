defmodule OnePassword.SharePolicy do
  @moduledoc """
  What an account allows when you share an item. An owner or admin of the account
  sets it, and 1Password enforces it.

    * `:allowed_types` - `:authenticated` means links for named people, and
      `:public` means links that anyone can open.
    * `:allowed_recipient_types` - whether you can name people by `:email`, by
      `:domain`, or both.
    * `:max_views` - `nil` means no limit.
    * `:files` - the rules for items with files. `:max_size` is in bytes, after
      encryption. A value that is `nil` has no rule of its own.
  """

  import OnePassword.Codec

  @enforce_keys [
    :max_expiry,
    :default_expiry,
    :allowed_types,
    :allowed_recipient_types,
    :files
  ]
  defstruct @enforce_keys ++ [:max_views]

  @type duration :: :one_hour | :one_day | :seven_days | :fourteen_days | :thirty_days
  @type share_type :: :authenticated | :public | String.t()
  @type recipient_type :: :email | :domain | String.t()

  @type t :: %__MODULE__{
          max_expiry: duration() | String.t(),
          default_expiry: duration() | String.t(),
          max_views: non_neg_integer() | nil,
          allowed_types: [share_type()],
          allowed_recipient_types: [recipient_type()],
          files: %{
            allowed: boolean(),
            max_size: non_neg_integer(),
            max_expiry: duration() | String.t() | nil,
            default_expiry: duration() | String.t() | nil,
            max_views: non_neg_integer() | nil,
            allowed_types: [share_type()] | nil,
            allowed_recipient_types: [recipient_type()] | nil
          }
        }

  @doc false
  defenum(:duration,
    one_hour: "OneHour",
    one_day: "OneDay",
    seven_days: "SevenDays",
    fourteen_days: "FourteenDays",
    thirty_days: "ThirtyDays"
  )

  @doc false
  defenum(:share_type, authenticated: "Authenticated", public: "Public")

  @doc false
  defenum(:recipient_type, email: "Email", domain: "Domain")

  @doc false
  def from_wire(map) do
    files = map["files"]

    struct!(
      __MODULE__,
      Map.put(
        rules_from_wire(map),
        :files,
        Map.merge(rules_from_wire(files), %{allowed: files["allowed"], max_size: files["maxSize"]})
      )
    )
  end

  @doc false
  def to_wire(%__MODULE__{files: files} = policy) do
    Map.put(
      rules_to_wire(policy),
      :files,
      Map.merge(rules_to_wire(files), %{allowed: files.allowed, maxSize: files.max_size})
    )
  end

  # The account and its files have the same rules. For files, each one is optional.
  defp rules_from_wire(map) do
    %{
      max_expiry: convert(map["maxExpiry"], &duration_from_wire/1),
      default_expiry: convert(map["defaultExpiry"], &duration_from_wire/1),
      max_views: map["maxViews"],
      allowed_types: convert(map["allowedTypes"], &share_type_from_wire/1),
      allowed_recipient_types: convert(map["allowedRecipientTypes"], &recipient_type_from_wire/1)
    }
  end

  defp rules_to_wire(rules) do
    drop_nils(%{
      maxExpiry: convert(rules.max_expiry, &duration_to_wire/1),
      defaultExpiry: convert(rules.default_expiry, &duration_to_wire/1),
      maxViews: rules.max_views,
      allowedTypes: convert(rules.allowed_types, &share_type_to_wire/1),
      allowedRecipientTypes: convert(rules.allowed_recipient_types, &recipient_type_to_wire/1)
    })
  end

  defp convert(nil, _fun), do: nil
  defp convert(list, fun) when is_list(list), do: Enum.map(list, fun)
  defp convert(value, fun), do: fun.(value)
end
