defmodule CommandedUtils.HelpersTest do
  use ExUnit.Case, async: true

  import CommandedUtils.Helpers

  describe "safe_to_decimal/1" do
    test "converts integer to decimal" do
      assert safe_to_decimal(10) == Decimal.new(10)
    end

    test "converts string to decimal" do
      assert safe_to_decimal("10.50") == Decimal.new("10.50")
    end

    test "converts float to decimal" do
      result = safe_to_decimal(10.5)
      assert Decimal.eq?(result, Decimal.from_float(10.5))
    end

    test "handles nil" do
      assert safe_to_decimal(nil) == Decimal.new(0)
    end

    test "returns decimal unchanged" do
      decimal = Decimal.new("100.50")
      assert safe_to_decimal(decimal) == decimal
    end
  end

  describe "safe_to_atom/1" do
    test "converts string to atom" do
      assert safe_to_atom("active") == :active
    end

    test "returns atom unchanged" do
      assert safe_to_atom(:pending) == :pending
    end

    test "handles nil" do
      assert safe_to_atom(nil) == nil
    end
  end

  describe "safe_to_integer/1" do
    test "converts string to integer" do
      assert safe_to_integer("42") == 42
    end

    test "returns integer unchanged" do
      assert safe_to_integer(42) == 42
    end

    test "rounds float to integer" do
      assert safe_to_integer(42.7) == 43
      assert safe_to_integer(42.3) == 42
    end

    test "converts decimal to integer" do
      assert safe_to_integer(Decimal.new("42")) == 42
    end

    test "handles nil" do
      assert safe_to_integer(nil) == nil
    end
  end

  describe "safe_to_boolean/1" do
    test "handles boolean values" do
      assert safe_to_boolean(true) == true
      assert safe_to_boolean(false) == false
    end

    test "handles integer values" do
      assert safe_to_boolean(1) == true
      assert safe_to_boolean(0) == false
    end

    test "handles string values" do
      assert safe_to_boolean("true") == true
      assert safe_to_boolean("false") == false
    end

    test "handles nil" do
      assert safe_to_boolean(nil) == false
    end

    test "handles other values" do
      assert safe_to_boolean("other") == false
    end
  end

  describe "decimal operations" do
    test "decimal_add/2 adds two values" do
      result = decimal_add(10, 5)
      assert Decimal.eq?(result, Decimal.new(15))
    end

    test "decimal_sub/2 subtracts two values" do
      result = decimal_sub(10, 3)
      assert Decimal.eq?(result, Decimal.new(7))
    end

    test "decimal_mult/2 multiplies two values" do
      result = decimal_mult(10, 5)
      assert Decimal.eq?(result, Decimal.new(50))
    end

    test "decimal_div/2 divides two values" do
      result = decimal_div(10, 2)
      assert Decimal.eq?(result, Decimal.new(5))
    end
  end

  describe "decimal comparisons" do
    test "decimal_gt_zero?/1 checks if greater than zero" do
      assert decimal_gt_zero?(10) == true
      assert decimal_gt_zero?(0) == false
      assert decimal_gt_zero?(-5) == false
    end

    test "decimal_lt_zero?/1 checks if less than zero" do
      assert decimal_lt_zero?(-5) == true
      assert decimal_lt_zero?(0) == false
      assert decimal_lt_zero?(10) == false
    end

    test "decimal_eq_zero?/1 checks if equal to zero" do
      assert decimal_eq_zero?(0) == true
      assert decimal_eq_zero?(10) == false
      assert decimal_eq_zero?(-5) == false
    end
  end

  describe "ensure_uuid/1" do
    test "generates UUID when nil" do
      uuid = ensure_uuid(nil)
      assert is_binary(uuid)
      assert String.length(uuid) == 36
    end

    test "returns existing UUID" do
      uuid = "existing-uuid"
      assert ensure_uuid(uuid) == uuid
    end
  end

  describe "parse_utc_datetime/1" do
    test "parses string to UTC datetime" do
      assert {:ok, datetime} = parse_utc_datetime("2024-01-01 12:00:00")
      assert %DateTime{} = datetime
      assert datetime.year == 2024
      assert datetime.month == 1
      assert datetime.day == 1
      assert datetime.hour == 12
    end

    test "parses ISO8601 string" do
      assert {:ok, datetime} = parse_utc_datetime("2024-01-01T12:00:00Z")
      assert %DateTime{} = datetime
    end

    test "returns datetime unchanged" do
      dt = ~U[2024-01-01 12:00:00Z]
      assert {:ok, ^dt} = parse_utc_datetime(dt)
    end

    test "handles nil" do
      assert {:ok, nil} = parse_utc_datetime(nil)
    end

    test "returns error for invalid input" do
      assert :error = parse_utc_datetime("invalid-datetime")
    end
  end

  describe "parse_utc_datetime!/1" do
    test "parses string to UTC datetime" do
      datetime = parse_utc_datetime!("2024-01-01 12:00:00")
      assert %DateTime{} = datetime
    end

    test "handles nil" do
      assert parse_utc_datetime!(nil) == nil
    end

    test "raises on invalid input" do
      assert_raise ArgumentError, fn ->
        parse_utc_datetime!("invalid")
      end
    end
  end

  describe "parse_date/1" do
    test "parses string to date" do
      assert {:ok, date} = parse_date("2024-01-01")
      assert date == ~D[2024-01-01]
    end

    test "returns date unchanged" do
      date = ~D[2024-01-01]
      assert {:ok, ^date} = parse_date(date)
    end

    test "handles nil" do
      assert {:ok, nil} = parse_date(nil)
    end

    test "returns error for invalid input" do
      assert :error = parse_date("invalid-date")
    end
  end

  describe "parse_date!/1" do
    test "parses string to date" do
      date = parse_date!("2024-01-01")
      assert date == ~D[2024-01-01]
    end

    test "handles nil" do
      assert parse_date!(nil) == nil
    end

    test "raises on invalid input" do
      assert_raise ArgumentError, fn ->
        parse_date!("invalid")
      end
    end
  end

  describe "parse_time/1" do
    test "parses string to time" do
      assert {:ok, time} = parse_time("12:30:00")
      assert time == ~T[12:30:00]
    end

    test "returns time unchanged" do
      time = ~T[12:30:00]
      assert {:ok, ^time} = parse_time(time)
    end

    test "handles nil" do
      assert {:ok, nil} = parse_time(nil)
    end

    test "returns error for invalid input" do
      assert :error = parse_time("invalid-time")
    end
  end

  describe "parse_naive_datetime/1" do
    test "parses string to naive datetime" do
      assert {:ok, datetime} = parse_naive_datetime("2024-01-01 12:00:00")
      assert datetime == ~N[2024-01-01 12:00:00]
    end

    test "returns naive datetime unchanged" do
      datetime = ~N[2024-01-01 12:00:00]
      assert {:ok, ^datetime} = parse_naive_datetime(datetime)
    end

    test "handles nil" do
      assert {:ok, nil} = parse_naive_datetime(nil)
    end

    test "returns error for invalid input" do
      assert :error = parse_naive_datetime("invalid")
    end
  end
end

