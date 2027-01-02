defmodule OnePassword.Shares do
  @moduledoc """
  Create links that share an item with people outside your account or vault.

      {:ok, item} = OnePassword.Items.get(client, vault_id, item_id)

      {:ok, link} =
        OnePassword.Shares.create(client, item,
          recipients: ["sam@example.com"],
          expires_after: :one_day
        )

  Treat a link as a secret, above all one that anyone can open. This package cannot
  cancel a link, so choose a short time.

  Every function takes `:timeout` in milliseconds as an option.
  """

  alias OnePassword.{Client, Codec, Error, Item, SharePolicy}

  @type recipient :: {:email, String.t()} | {:domain, String.t()}

  @doc "Gets what the account allows when you share this item."
  @spec get_policy(OnePassword.client(), Item.t(), keyword()) ::
          {:ok, SharePolicy.t()} | {:error, Error.t()}
  def get_policy(client, %Item{} = item, opts \\ []) do
    params = %{vault_id: item.vault_id, item_id: item.id}

    with {:ok, policy} <- Client.request(client, "ItemsSharesGetAccountPolicy", params, opts) do
      {:ok, SharePolicy.from_wire(policy)}
    end
  end

  @doc """
  Checks email addresses and domains against a policy.

      {:ok, [email: "sam@example.com", domain: "example.org"]} =
        OnePassword.Shares.validate_recipients(client, policy, ["sam@example.com", "example.org"])

  `create/4` does this for you.
  """
  @spec validate_recipients(OnePassword.client(), SharePolicy.t(), [String.t()], keyword()) ::
          {:ok, [recipient()]} | {:error, Error.t()}
  def validate_recipients(client, %SharePolicy{} = policy, recipients, opts \\ [])
      when is_list(recipients) do
    params = %{policy: SharePolicy.to_wire(policy), recipients: recipients}

    with {:ok, valid} <- Client.request(client, "ItemsSharesValidateRecipients", params, opts) do
      {:ok, Enum.map(valid, &recipient_from_wire/1)}
    end
  end

  @doc """
  Creates a link to an item, and returns it.

  Values:

    * `:recipients` (required) - who can open the link. Give a list of email
      addresses, such as `"sam@example.com"`, and domains, such as `"example.com"`.
      A domain means everyone with an email address there. For a link that **anyone**
      can open, pass `:anyone`.
    * `:expires_after` - `:one_hour`, `:one_day`, `:seven_days`, `:fourteen_days` or
      `:thirty_days`. If you leave it out, the account's default applies.
    * `:one_time` - set to `true` to let each person view the item only once.
      Default `false`.
    * `:policy` - the result of `get_policy/3`, if you have it. This saves a request.

  The account's policy can refuse a link, for example one that anyone can open.
  `:timeout` applies to each request. This function makes up to three.
  """
  @spec create(OnePassword.client(), Item.t(), keyword(), keyword()) ::
          {:ok, String.t()} | {:error, Error.t()}
  def create(client, %Item{} = item, attrs, opts \\ []) do
    attrs =
      Codec.validate_attrs!(attrs, [:recipients, :expires_after, :policy, one_time: false])

    recipients = check_recipients!(attrs[:recipients])
    expires_after = attrs[:expires_after] && SharePolicy.duration_to_wire(attrs[:expires_after])

    with {:ok, policy} <- fetch_policy(client, item, attrs[:policy], opts),
         {:ok, recipients} <- resolve_recipients(client, policy, recipients, opts) do
      share =
        Codec.drop_nils(%{
          recipients: recipients,
          expireAfter: expires_after,
          oneTimeOnly: attrs[:one_time]
        })

      params = %{item: Item.to_wire(item), policy: SharePolicy.to_wire(policy), params: share}
      Client.request(client, "ItemsSharesCreate", params, opts)
    end
  end

  # With no recipients, 1Password makes a link that anyone can open. Make sure that
  # nobody asks for that by mistake.
  defp check_recipients!(:anyone), do: :anyone

  defp check_recipients!([_ | _] = recipients) do
    if Enum.all?(recipients, &is_binary/1), do: recipients, else: recipients_error()
  end

  defp check_recipients!(_other), do: recipients_error()

  defp recipients_error do
    raise ArgumentError,
          "a share needs :recipients, as a list of email addresses and domains, or :anyone"
  end

  defp fetch_policy(client, item, nil, opts), do: get_policy(client, item, opts)
  defp fetch_policy(_client, _item, %SharePolicy{} = policy, _opts), do: {:ok, policy}

  defp resolve_recipients(_client, _policy, :anyone, _opts), do: {:ok, nil}

  defp resolve_recipients(client, policy, recipients, opts) do
    case validate_recipients(client, policy, recipients, opts) do
      {:ok, [_ | _] = valid} when length(valid) == length(recipients) ->
        {:ok, Enum.map(valid, &recipient_to_wire/1)}

      {:ok, _fewer} ->
        {:error, %Error{type: :invalid_recipient, message: "1Password did not accept everyone"}}

      {:error, error} ->
        {:error, error}
    end
  end

  defp recipient_from_wire(%{"type" => "Email", "parameters" => %{"email" => email}}),
    do: {:email, email}

  defp recipient_from_wire(%{"type" => "Domain", "parameters" => %{"domain" => domain}}),
    do: {:domain, domain}

  @doc false
  def recipient_to_wire({:email, email}), do: %{type: "Email", parameters: %{email: email}}
  def recipient_to_wire({:domain, domain}), do: %{type: "Domain", parameters: %{domain: domain}}
end
