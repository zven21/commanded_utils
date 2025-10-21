defmodule CommandedUtils.Type do
  @moduledoc """
  Defines the core type system for Commands and Events.

  This module provides the `deftype` macro which wraps Ecto.Schema
  to provide type-safe, validated structures.
  """

  import Ecto.Schema, only: [embedded_schema: 1]

  defmacro deftype(do: block) do
    quote do
      embedded_schema do
        field(:version, :integer, default: 1)
        unquote(block)
      end
    end
  end

  defmacro __using__(_opts) do
    quote do
      use Ecto.Schema
      import CommandedUtils.Type, only: [deftype: 1]
      import Ecto.Changeset

      @type t() :: %__MODULE__{}
      @primary_key false

      # Initialize @required_fields if not set
      Module.register_attribute(__MODULE__, :required_fields, persist: false)

      def new(structs) when is_list(structs) do
        structs
        |> Enum.map(fn item -> __MODULE__.new(item) end)
        |> Enum.group_by(
          fn {is_valid, _} -> is_valid end,
          fn {_, value} -> value end
        )
        |> map_results()
      end

      def new(params) do
        case changeset(struct(__MODULE__), params) do
          %{valid?: true} = changes ->
            {:ok, apply_changes(changes)}

          changes ->
            {
              :error,
              Ecto.Changeset.traverse_errors(changes, fn {message, opts} ->
                Regex.replace(~r"%{(\w+)}", message, fn _, key ->
                  opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
                end)
              end)
            }
        end
      end

      def new!(params) do
        case new(params) do
          {:ok, value} -> value
          {:error, reason} -> raise RuntimeError, message: inspect(reason)
        end
      end

      def changeset(struct, params) do
        changeset =
          struct
          |> cast(params, fields())
          |> validate_required_fields(@required_fields)

        Enum.reduce(embedded_fields(), changeset, fn field, changeset ->
          cast_and_validate_required_embed(changeset, field, @required_fields)
        end)
      end

      def validate_required_fields(changeset, nil), do: changeset

      def validate_required_fields(changeset, :all) do
        Ecto.Changeset.validate_required(changeset, fields())
      end

      def validate_required_fields(changeset, required_fields) do
        Ecto.Changeset.validate_required(
          changeset,
          Enum.filter(fields(), fn field -> field in required_fields end)
        )
      end

      def cast_and_validate_required_embed(changeset, field, nil) do
        cast_embed(changeset, field)
      end

      def cast_and_validate_required_embed(changeset, field, :all) do
        cast_embed(changeset, field, required: true)
      end

      def cast_and_validate_required_embed(changeset, field, required_fields) do
        cast_embed(changeset, field, required: field in required_fields)
      end

      defp map_results(%{error: errors}), do: {:error, errors}
      defp map_results(%{ok: results}), do: {:ok, results}
      defp map_results(_), do: {:ok, []}

      defp fields do
        __MODULE__.__schema__(:fields) -- embedded_fields()
      end

      defp embedded_fields, do: __MODULE__.__schema__(:embeds)

      defoverridable new: 1, new!: 1, changeset: 2
    end
  end
end
