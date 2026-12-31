defmodule OnePassword.Codec do
  @moduledoc false
  # Helpers for turning the core's JSON maps into structs and back.

  @doc """
  Defines `name_to_wire/1` and `name_from_wire/1` for a list of `{atom, string}` pairs.

  An unknown string from the core is kept as a string, so it survives an update.
  An unknown atom from the caller raises, because the core would accept it silently.
  """
  defmacro defenum(name, pairs) do
    quote bind_quoted: [name: name, pairs: pairs] do
      for {atom, wire} <- pairs do
        def unquote(:"#{name}_to_wire")(unquote(atom)), do: unquote(wire)
        def unquote(:"#{name}_from_wire")(unquote(wire)), do: unquote(atom)
      end

      def unquote(:"#{name}_to_wire")(value) when is_binary(value), do: value

      def unquote(:"#{name}_to_wire")(value) do
        raise ArgumentError,
              "unknown #{unquote(name)} #{inspect(value)}, " <>
                "expected one of: #{unquote(pairs |> Keyword.keys() |> Enum.map_join(", ", &inspect/1))}"
      end

      def unquote(:"#{name}_from_wire")(value) when is_binary(value), do: value
    end
  end

  def time_from_wire(nil), do: nil

  def time_from_wire(value) do
    {:ok, time, _offset} = DateTime.from_iso8601(value)
    time
  end

  def time_to_wire(nil), do: nil
  def time_to_wire(%DateTime{} = time), do: DateTime.to_iso8601(time)

  @doc """
  Checks keys and fills in defaults, like `Keyword.validate!/2`.

  That function prints every value when a key is wrong. This one prints only
  keys, because the values can be secrets.
  """
  def validate_attrs!(attrs, allowed) do
    defaults = Enum.filter(allowed, &is_tuple/1)
    names = Enum.map(allowed, fn name -> if is_tuple(name), do: elem(name, 0), else: name end)

    case Keyword.keys(attrs) -- names do
      [] -> Keyword.merge(defaults, attrs)
      keys -> raise ArgumentError, "unknown or repeated keys: #{inspect(keys)}"
    end
  end

  def drop_nils(map), do: Map.reject(map, fn {_key, value} -> is_nil(value) end)
end
