defmodule OnePassword.Item.Website do
  @moduledoc """
  A website where 1Password can fill in an item.

  `:autofill` says when to fill:

    * `:anywhere_on_website` - any page of the site, with subdomains (the default)
    * `:exact_domain` - only when the host and port match
    * `:never`
  """

  import OnePassword.Codec

  @enforce_keys [:url]
  defstruct [:url, label: "website", autofill: :anywhere_on_website]

  @type t :: %__MODULE__{
          url: String.t(),
          label: String.t(),
          autofill: :anywhere_on_website | :exact_domain | :never | String.t()
        }

  @doc false
  defenum(:autofill,
    anywhere_on_website: "AnywhereOnWebsite",
    exact_domain: "ExactDomain",
    never: "Never"
  )

  @doc false
  def from_wire(map) do
    %__MODULE__{
      url: map["url"],
      label: map["label"],
      autofill: autofill_from_wire(map["autofillBehavior"])
    }
  end

  @doc false
  def to_wire(%__MODULE__{} = website) do
    %{
      url: website.url,
      label: website.label,
      autofillBehavior: autofill_to_wire(website.autofill)
    }
  end
end
