defmodule CommandedUtils.Helpers do
  @moduledoc """
  Common helper functions for type conversions and transformations.

  These helpers are useful in projectors and aggregates for safely
  converting between different data types.

  ## Usage

      import CommandedUtils.Helpers

      def apply(state, %ItemCreated{} = evt) do
        %State{
          price: safe_to_decimal(evt.price),
          status: safe_to_atom(evt.status),
          quantity: safe_to_integer(evt.quantity)
        }
      end

  All conversion functions handle `nil` values gracefully and
  provide safe transformations between types.
  """

  @doc """
  Converts a value to Decimal safely, handling various input types.

  ## Examples

      iex> safe_to_decimal(10)
      #Decimal<10>

      iex> safe_to_decimal("10.50")
      #Decimal<10.50>

      iex> safe_to_decimal(nil)
      #Decimal<0>

      iex> safe_to_decimal(10.5)
      #Decimal<10.5>
  """
  def safe_to_decimal(nil), do: Decimal.new(0)
  def safe_to_decimal(value) when is_binary(value), do: Decimal.new(value)
  def safe_to_decimal(value) when is_integer(value), do: Decimal.new(value)
  def safe_to_decimal(value) when is_float(value), do: Decimal.from_float(value)
  def safe_to_decimal(%Decimal{} = value), do: value

  @doc """
  Converts a value to an atom safely.

  ## Examples

      iex> safe_to_atom("active")
      :active

      iex> safe_to_atom(:pending)
      :pending

      iex> safe_to_atom(nil)
      nil
  """
  def safe_to_atom(nil), do: nil
  def safe_to_atom(value) when is_atom(value), do: value
  def safe_to_atom(value) when is_binary(value), do: String.to_existing_atom(value)

  @doc """
  Converts a value to an integer safely.

  ## Examples

      iex> safe_to_integer("42")
      42

      iex> safe_to_integer(42)
      42

      iex> safe_to_integer(42.7)
      43

      iex> safe_to_integer(nil)
      nil
  """
  def safe_to_integer(nil), do: nil
  def safe_to_integer(value) when is_integer(value), do: value
  def safe_to_integer(value) when is_binary(value), do: String.to_integer(value)
  def safe_to_integer(value) when is_float(value), do: round(value)
  def safe_to_integer(%Decimal{} = value), do: Decimal.to_integer(value)

  @doc """
  Converts a value to a string safely.

  ## Examples

      iex> safe_to_string(42)
      "42"

      iex> safe_to_string(:active)
      "active"

      iex> safe_to_string(nil)
      nil
  """
  def safe_to_string(nil), do: nil
  def safe_to_string(value) when is_binary(value), do: value
  def safe_to_string(value), do: Kernel.to_string(value)

  @doc """
  Converts a value to a boolean safely.

  ## Examples

      iex> safe_to_boolean(true)
      true

      iex> safe_to_boolean(1)
      true

      iex> safe_to_boolean("true")
      true

      iex> safe_to_boolean(0)
      false

      iex> safe_to_boolean(nil)
      false
  """
  def safe_to_boolean(nil), do: false
  def safe_to_boolean(true), do: true
  def safe_to_boolean(false), do: false
  def safe_to_boolean(1), do: true
  def safe_to_boolean(0), do: false
  def safe_to_boolean("true"), do: true
  def safe_to_boolean("false"), do: false
  def safe_to_boolean(_), do: false

  @doc """
  Converts a value to DateTime safely using Ecto.Type.cast.

  ## Examples

      iex> safe_to_datetime("2024-01-01T00:00:00Z")
      ~U[2024-01-01 00:00:00Z]

      iex> safe_to_datetime(nil)
      nil
  """
  def safe_to_datetime(nil), do: nil
  def safe_to_datetime(%DateTime{} = dt), do: dt

  def safe_to_datetime(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, dt, _} -> dt
      _ -> nil
    end
  end

  @doc """
  Parses a value to UTC DateTime using Ecto.Type.cast.

  This is useful in projectors when converting event datetime fields.

  ## Examples

      iex> parse_utc_datetime("2024-01-01 12:00:00")
      {:ok, ~U[2024-01-01 12:00:00Z]}

      iex> parse_utc_datetime(~U[2024-01-01 12:00:00Z])
      {:ok, ~U[2024-01-01 12:00:00Z]}

      iex> parse_utc_datetime(nil)
      {:ok, nil}

      iex> parse_utc_datetime("invalid")
      :error
  """
  def parse_utc_datetime(nil), do: {:ok, nil}
  def parse_utc_datetime(value), do: Ecto.Type.cast(:utc_datetime, value)

  @doc """
  Parses a value to UTC DateTime, raising on error.

  ## Examples

      iex> parse_utc_datetime!("2024-01-01 12:00:00")
      ~U[2024-01-01 12:00:00Z]

      iex> parse_utc_datetime!(nil)
      nil
  """
  def parse_utc_datetime!(nil), do: nil

  def parse_utc_datetime!(value) do
    case parse_utc_datetime(value) do
      {:ok, datetime} -> datetime
      :error -> raise ArgumentError, "cannot parse #{inspect(value)} as utc_datetime"
    end
  end

  @doc """
  Parses a value to Date using Ecto.Type.cast.

  This is useful in projectors when converting event date fields.

  ## Examples

      iex> parse_date("2024-01-01")
      {:ok, ~D[2024-01-01]}

      iex> parse_date(~D[2024-01-01])
      {:ok, ~D[2024-01-01]}

      iex> parse_date(nil)
      {:ok, nil}

      iex> parse_date("invalid")
      :error
  """
  def parse_date(nil), do: {:ok, nil}
  def parse_date(value), do: Ecto.Type.cast(:date, value)

  @doc """
  Parses a value to Date, raising on error.

  ## Examples

      iex> parse_date!("2024-01-01")
      ~D[2024-01-01]

      iex> parse_date!(nil)
      nil
  """
  def parse_date!(nil), do: nil

  def parse_date!(value) do
    case parse_date(value) do
      {:ok, date} -> date
      :error -> raise ArgumentError, "cannot parse #{inspect(value)} as date"
    end
  end

  @doc """
  Parses a value to Time using Ecto.Type.cast.

  ## Examples

      iex> parse_time("12:30:00")
      {:ok, ~T[12:30:00]}

      iex> parse_time(nil)
      {:ok, nil}
  """
  def parse_time(nil), do: {:ok, nil}
  def parse_time(value), do: Ecto.Type.cast(:time, value)

  @doc """
  Parses a value to Time, raising on error.
  """
  def parse_time!(nil), do: nil

  def parse_time!(value) do
    case parse_time(value) do
      {:ok, time} -> time
      :error -> raise ArgumentError, "cannot parse #{inspect(value)} as time"
    end
  end

  @doc """
  Parses a value to naive DateTime using Ecto.Type.cast.

  ## Examples

      iex> parse_naive_datetime("2024-01-01 12:00:00")
      {:ok, ~N[2024-01-01 12:00:00]}

      iex> parse_naive_datetime(nil)
      {:ok, nil}
  """
  def parse_naive_datetime(nil), do: {:ok, nil}
  def parse_naive_datetime(value), do: Ecto.Type.cast(:naive_datetime, value)

  @doc """
  Parses a value to naive DateTime, raising on error.
  """
  def parse_naive_datetime!(nil), do: nil

  def parse_naive_datetime!(value) do
    case parse_naive_datetime(value) do
      {:ok, datetime} -> datetime
      :error -> raise ArgumentError, "cannot parse #{inspect(value)} as naive_datetime"
    end
  end

  @doc """
  Ensures a UUID exists, generating one if needed.

  ## Examples

      iex> ensure_uuid("existing-uuid")
      "existing-uuid"

      iex> ensure_uuid(nil)
      "generated-uuid-here"
  """
  def ensure_uuid(nil), do: Ecto.UUID.generate()
  def ensure_uuid(uuid) when is_binary(uuid), do: uuid

  @doc """
  Safely adds two decimal values.

  ## Examples

      iex> decimal_add(Decimal.new(10), Decimal.new(5))
      #Decimal<15>

      iex> decimal_add(10, 5)
      #Decimal<15>
  """
  def decimal_add(a, b), do: Decimal.add(safe_to_decimal(a), safe_to_decimal(b))

  @doc """
  Safely subtracts two decimal values.
  """
  def decimal_sub(a, b), do: Decimal.sub(safe_to_decimal(a), safe_to_decimal(b))

  @doc """
  Safely multiplies two decimal values.
  """
  def decimal_mult(a, b), do: Decimal.mult(safe_to_decimal(a), safe_to_decimal(b))

  @doc """
  Safely divides two decimal values.
  """
  def decimal_div(a, b), do: Decimal.div(safe_to_decimal(a), safe_to_decimal(b))

  @doc """
  Checks if a decimal value is greater than zero.

  ## Examples

      iex> decimal_gt_zero?(Decimal.new(10))
      true

      iex> decimal_gt_zero?(0)
      false
  """
  def decimal_gt_zero?(value), do: Decimal.gt?(safe_to_decimal(value), Decimal.new(0))

  @doc """
  Checks if a decimal value is less than zero.
  """
  def decimal_lt_zero?(value), do: Decimal.lt?(safe_to_decimal(value), Decimal.new(0))

  @doc """
  Checks if a decimal value equals zero.
  """
  def decimal_eq_zero?(value), do: Decimal.eq?(safe_to_decimal(value), Decimal.new(0))
end
