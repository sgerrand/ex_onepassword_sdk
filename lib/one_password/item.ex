defmodule OnePassword.Item do
  @moduledoc """
  An item, such as a login or a secure note, with all its fields.

  Notes and field values are hidden when you inspect the struct.
  """

  import OnePassword.Codec
  alias OnePassword.Item.{Field, File, Section, Website}

  @derive {Inspect, except: [:notes]}
  @enforce_keys [:id, :title, :category, :vault_id, :version]
  defstruct [
    :id,
    :title,
    :category,
    :vault_id,
    :version,
    :document,
    :created_at,
    :updated_at,
    fields: [],
    sections: [],
    notes: "",
    tags: [],
    websites: [],
    files: []
  ]

  @type category ::
          :login
          | :secure_note
          | :credit_card
          | :crypto_wallet
          | :identity
          | :password
          | :document
          | :api_credentials
          | :bank_account
          | :database
          | :driver_license
          | :email
          | :medical_record
          | :membership
          | :outdoor_license
          | :passport
          | :rewards
          | :router
          | :server
          | :ssh_key
          | :social_security_number
          | :software_license
          | :person
          | :unsupported
          | String.t()

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          category: category(),
          vault_id: String.t(),
          version: non_neg_integer(),
          document: File.t() | nil,
          created_at: DateTime.t(),
          updated_at: DateTime.t(),
          fields: [Field.t()],
          sections: [Section.t()],
          notes: String.t(),
          tags: [String.t()],
          websites: [Website.t()],
          files: [File.t()]
        }

  @doc false
  defenum(:category,
    login: "Login",
    secure_note: "SecureNote",
    credit_card: "CreditCard",
    crypto_wallet: "CryptoWallet",
    identity: "Identity",
    password: "Password",
    document: "Document",
    api_credentials: "ApiCredentials",
    bank_account: "BankAccount",
    database: "Database",
    driver_license: "DriverLicense",
    email: "Email",
    medical_record: "MedicalRecord",
    membership: "Membership",
    outdoor_license: "OutdoorLicense",
    passport: "Passport",
    rewards: "Rewards",
    router: "Router",
    server: "Server",
    ssh_key: "SshKey",
    social_security_number: "SocialSecurityNumber",
    software_license: "SoftwareLicense",
    person: "Person",
    unsupported: "Unsupported"
  )

  @doc false
  def from_wire(map) do
    %__MODULE__{
      id: map["id"],
      title: map["title"],
      category: category_from_wire(map["category"]),
      vault_id: map["vaultId"],
      version: map["version"],
      document: File.document_from_wire(map["document"]),
      created_at: time_from_wire(map["createdAt"]),
      updated_at: time_from_wire(map["updatedAt"]),
      fields: Enum.map(map["fields"], &Field.from_wire/1),
      sections: Enum.map(map["sections"], &Section.from_wire/1),
      notes: map["notes"],
      tags: map["tags"],
      websites: Enum.map(map["websites"], &Website.from_wire/1),
      files: Enum.map(map["files"], &File.from_wire/1)
    }
  end

  @doc false
  def to_wire(%__MODULE__{} = item) do
    drop_nils(%{
      id: item.id,
      title: item.title,
      category: category_to_wire(item.category),
      vaultId: item.vault_id,
      version: item.version,
      document: File.document_to_wire(item.document),
      createdAt: time_to_wire(item.created_at),
      updatedAt: time_to_wire(item.updated_at),
      fields: Enum.map(item.fields, &Field.to_wire/1),
      sections: Enum.map(item.sections, &Section.to_wire/1),
      notes: item.notes,
      tags: item.tags,
      websites: Enum.map(item.websites, &Website.to_wire/1),
      files: Enum.map(item.files, &File.to_wire/1)
    })
  end
end
