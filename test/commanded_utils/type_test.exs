defmodule CommandedUtils.TypeTest do
  use ExUnit.Case, async: true

  describe "type definition" do
    defmodule SimpleType do
      @required_fields ~w(name)a

      use CommandedUtils.Type

      deftype do
        field(:name, :string)
        field(:age, :integer)
        field(:email, :string)
      end
    end

    test "creates struct with fields" do
      params = %{name: "John", age: 30, email: "john@example.com"}

      assert {:ok, result} = SimpleType.new(params)
      assert result.name == "John"
      assert result.age == 30
      assert result.email == "john@example.com"
    end

    test "validates required fields" do
      params = %{age: 30}

      assert {:error, errors} = SimpleType.new(params)
      assert errors[:name] != nil
    end

    test "allows optional fields to be nil" do
      params = %{name: "John"}

      assert {:ok, result} = SimpleType.new(params)
      assert result.name == "John"
      assert result.age == nil
      assert result.email == nil
    end
  end

  describe "embedded schemas" do
    defmodule Address do
      use Ecto.Schema
      import Ecto.Changeset

      @primary_key false
      embedded_schema do
        field(:street, :string)
        field(:city, :string)
        field(:zip, :string)
      end

      def changeset(struct, params) do
        struct
        |> cast(params, [:street, :city, :zip])
        |> validate_required([:street, :city])
      end
    end

    defmodule Person do
      @required_fields ~w(name address)a

      use CommandedUtils.Type

      deftype do
        field(:name, :string)
        embeds_one(:address, Address)
      end
    end

    test "validates embedded schemas" do
      params = %{
        name: "John",
        address: %{
          street: "123 Main St",
          city: "Springfield",
          zip: "12345"
        }
      }

      assert {:ok, person} = Person.new(params)
      assert person.name == "John"
      assert person.address.street == "123 Main St"
      assert person.address.city == "Springfield"
    end

    test "requires embedded schema when in required_fields" do
      # Missing address
      params = %{name: "John"}

      assert {:error, errors} = Person.new(params)
      assert errors[:address] != nil
    end

    test "validates required fields in embedded schema" do
      params = %{
        name: "John",
        # Missing city
        address: %{street: "123 Main St"}
      }

      assert {:error, errors} = Person.new(params)
      assert errors[:address] != nil
    end
  end

  describe "list validation" do
    defmodule Item do
      use Ecto.Schema
      import Ecto.Changeset

      @primary_key false
      embedded_schema do
        field(:name, :string)
        field(:quantity, :integer)
      end

      def changeset(struct, params) do
        struct
        |> cast(params, [:name, :quantity])
        |> validate_required([:name, :quantity])
        |> validate_number(:quantity, greater_than: 0)
      end
    end

    defmodule Order do
      @required_fields ~w(items)a

      use CommandedUtils.Type

      deftype do
        field(:order_id, Ecto.UUID)
        embeds_many(:items, Item)
      end
    end

    test "creates type with list of items" do
      items = [
        %{name: "Widget", quantity: 2},
        %{name: "Gadget", quantity: 1}
      ]

      {:ok, order} = Order.new(%{items: items})

      assert length(order.items) == 2
      assert Enum.at(order.items, 0).name == "Widget"
      assert Enum.at(order.items, 1).quantity == 1
    end

    test "validates items in list" do
      items = [
        %{name: "Widget", quantity: 2},
        # Invalid: quantity must be > 0
        %{name: "Invalid", quantity: 0}
      ]

      assert {:error, errors} = Order.new(%{items: items})
      assert errors[:items]
    end
  end

  describe "new! function" do
    defmodule TestType do
      @required_fields ~w(value)a

      use CommandedUtils.Type

      deftype do
        field(:value, :string)
      end
    end

    test "returns struct on success" do
      result = TestType.new!(%{value: "test"})
      assert result.value == "test"
    end

    test "raises on validation error" do
      assert_raise RuntimeError, fn ->
        TestType.new!(%{})
      end
    end
  end

  describe "batch validation" do
    defmodule BatchType do
      @required_fields ~w(name)a

      use CommandedUtils.Type

      deftype do
        field(:name, :string)
      end
    end

    test "validates list of structs" do
      items = [
        %{name: "Item 1"},
        %{name: "Item 2"},
        %{name: "Item 3"}
      ]

      assert {:ok, results} = BatchType.new(items)
      assert length(results) == 3
      assert Enum.at(results, 0).name == "Item 1"
    end

    test "returns errors for invalid items in list" do
      items = [
        %{name: "Item 1"},
        # Missing name
        %{},
        %{name: "Item 3"}
      ]

      assert {:error, errors} = BatchType.new(items)
      assert length(errors) == 1
    end

    test "handles empty list" do
      assert {:ok, []} = BatchType.new([])
    end
  end

  describe "custom changeset" do
    defmodule CustomValidationType do
      @required_fields ~w(email)a

      use CommandedUtils.Type

      deftype do
        field(:email, :string)
        field(:age, :integer)
      end

      def changeset(struct, params) do
        struct
        |> super(params)
        |> validate_format(:email, ~r/@/)
        |> validate_number(:age, greater_than_or_equal_to: 18)
      end
    end

    test "applies custom validations" do
      params = %{email: "invalid-email", age: 15}

      assert {:error, errors} = CustomValidationType.new(params)
      assert errors[:email]
      assert errors[:age]
    end

    test "passes when validations succeed" do
      params = %{email: "john@example.com", age: 25}

      assert {:ok, result} = CustomValidationType.new(params)
      assert result.email == "john@example.com"
      assert result.age == 25
    end
  end
end
