defmodule CommandedUtils.EventTest do
  use ExUnit.Case, async: true

  describe "basic event" do
    defmodule UserRegistered do
      use CommandedUtils.Event

      defevent do
        field(:user_id, Ecto.UUID)
        field(:email, :string)
        field(:name, :string)
      end
    end

    test "creates valid event" do
      params = %{
        user_id: Ecto.UUID.generate(),
        email: "john@example.com",
        name: "John Doe"
      }

      assert {:ok, evt} = UserRegistered.new(params)
      assert evt.user_id == params.user_id
      assert evt.email == params.email
      assert evt.name == params.name
      assert evt.version == 1
    end

    test "includes version field by default" do
      params = %{
        user_id: Ecto.UUID.generate(),
        email: "john@example.com",
        name: "John Doe"
      }

      {:ok, evt} = UserRegistered.new(params)
      assert evt.version == 1
    end
  end

  describe "event versioning" do
    defmodule AccountOpened do
      use CommandedUtils.Event

      # Version 2 adds new fields
      defevent version: 2 do
        field(:account_id, Ecto.UUID)
        field(:balance, :decimal)
        # Added in v2
        field(:currency, :string)
      end

      # Upcast v1 to v2
      def upcast(%{"version" => 1} = params, _metadata, 2) do
        Map.put(params, "currency", "USD")
      end

      def upcast(params, _metadata, 1), do: params
    end

    test "creates event with current version" do
      params = %{
        account_id: Ecto.UUID.generate(),
        balance: "100.00",
        currency: "EUR"
      }

      {:ok, evt} = AccountOpened.new(params)
      assert evt.version == 2
      assert evt.currency == "EUR"
    end

    test "upcasts old events to current version" do
      # Old event from event store (v1)
      old_params = %{
        "version" => 1,
        "account_id" => Ecto.UUID.generate(),
        "balance" => "100.00"
      }

      # Upcast to v2
      upcasted = AccountOpened.upcast(old_params, %{})

      assert upcasted["version"] == 2
      assert upcasted["currency"] == "USD"
    end

    test "does not modify events at current version" do
      params = %{
        "version" => 2,
        "account_id" => Ecto.UUID.generate(),
        "balance" => "100.00",
        "currency" => "EUR"
      }

      upcasted = AccountOpened.upcast(params, %{})

      assert upcasted["version"] == 2
      assert upcasted["currency"] == "EUR"
    end

    test "adds version 1 if not present" do
      params = %{
        "account_id" => Ecto.UUID.generate(),
        "balance" => "100.00"
      }

      upcasted = AccountOpened.upcast(params, %{})

      assert upcasted["version"] == 2
      assert upcasted["currency"] == "USD"
    end
  end

  describe "multi-version upcasting" do
    defmodule OrderPlaced do
      use CommandedUtils.Event

      defevent version: 3 do
        field(:order_id, Ecto.UUID)
        field(:amount, :decimal)
        # Added in v2
        field(:payment_method, :string)
        # Added in v3
        field(:shipping_address, :map)
      end

      # v1 -> v2
      def upcast(%{"version" => 1} = params, _metadata, 2) do
        Map.put(params, "payment_method", "cash")
      end

      # v2 -> v3
      def upcast(%{"version" => 2} = params, _metadata, 3) do
        Map.put(params, "shipping_address", nil)
      end

      def upcast(params, _metadata, 1), do: params
      def upcast(params, _metadata, 2), do: params
    end

    test "recursively upcasts from v1 to v3" do
      old_params = %{
        "version" => 1,
        "order_id" => Ecto.UUID.generate(),
        "amount" => "50.00"
      }

      upcasted = OrderPlaced.upcast(old_params, %{})

      assert upcasted["version"] == 3
      assert upcasted["payment_method"] == "cash"
      assert upcasted["shipping_address"] == nil
    end

    test "upcasts from v2 to v3" do
      params = %{
        "version" => 2,
        "order_id" => Ecto.UUID.generate(),
        "amount" => "50.00",
        "payment_method" => "credit_card"
      }

      upcasted = OrderPlaced.upcast(params, %{})

      assert upcasted["version"] == 3
      assert upcasted["payment_method"] == "credit_card"
      assert upcasted["shipping_address"] == nil
    end
  end

  describe "event validation" do
    defmodule ProductCreated do
      @required_fields ~w(product_id name price)a

      use CommandedUtils.Event

      defevent do
        field(:product_id, Ecto.UUID)
        field(:name, :string)
        field(:price, :decimal)
        field(:description, :string)
      end
    end

    test "validates required fields" do
      params = %{description: "A product"}

      assert {:error, errors} = ProductCreated.new(params)
      assert errors[:product_id]
      assert errors[:name]
      assert errors[:price]
    end

    test "allows optional fields to be nil" do
      params = %{
        product_id: Ecto.UUID.generate(),
        name: "Widget",
        price: "10.00"
      }

      assert {:ok, evt} = ProductCreated.new(params)
      assert evt.description == nil
    end
  end
end
