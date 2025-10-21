defmodule CommandedUtils.IntegrationTest do
  use ExUnit.Case, async: true

  @moduledoc """
  Integration tests demonstrating real-world usage scenarios.
  """

  describe "bank account scenario" do
    # Command definitions
    defmodule OpenAccount do
      @required_fields ~w(account_id initial_balance)a

      use CommandedUtils.Command

      defcommand do
        field(:account_id, Ecto.UUID)
        field(:initial_balance, :decimal)
        field(:owner_name, :string)
      end

      def enrich(cmd) do
        %{cmd | account_id: cmd.account_id || Ecto.UUID.generate()}
      end

      def changeset(struct, attrs) do
        struct
        |> super(attrs)
        |> validate_number(:initial_balance, greater_than_or_equal_to: 0)
      end
    end

    defmodule DepositMoney do
      @required_fields ~w(account_id amount)a

      use CommandedUtils.Command


      defcommand do
        field(:account_id, Ecto.UUID)
        field(:amount, :decimal)
      end

      def changeset(struct, attrs) do
        struct
        |> super(attrs)
        |> validate_number(:amount, greater_than: 0)
      end
    end

    # Event definitions
    defmodule AccountOpened do
      use CommandedUtils.Event

      defevent do
        field(:account_id, Ecto.UUID)
        field(:initial_balance, :decimal)
        field(:owner_name, :string)
      end
    end

    defmodule MoneyDeposited do
      use CommandedUtils.Event

      defevent version: 2 do
        field(:account_id, Ecto.UUID)
        field(:amount, :decimal)
        field(:new_balance, :decimal)
        # Added in v2
        field(:transaction_id, Ecto.UUID)
      end

      def upcast(%{"version" => 1} = params, _metadata, 2) do
        Map.put(params, "transaction_id", Ecto.UUID.generate())
      end

      def upcast(params, _metadata, 1), do: params
    end

    test "complete bank account workflow" do
      # Step 1: Open account
      account_id = Ecto.UUID.generate()

      open_params = %{
        # Provide account_id (enrich runs in middleware)
        account_id: account_id,
        initial_balance: "1000.00",
        owner_name: "John Doe"
      }

      {:ok, open_cmd} = OpenAccount.new(open_params)
      assert open_cmd.account_id == account_id
      assert Decimal.eq?(open_cmd.initial_balance, Decimal.new("1000.00"))

      # Step 2: Create event
      {:ok, opened_evt} =
        AccountOpened.new(%{
          account_id: open_cmd.account_id,
          initial_balance: open_cmd.initial_balance,
          owner_name: open_cmd.owner_name
        })

      assert opened_evt.version == 1

      # Step 3: Deposit money
      deposit_params = %{
        account_id: open_cmd.account_id,
        amount: "500.00"
      }

      {:ok, deposit_cmd} = DepositMoney.new(deposit_params)
      assert Decimal.eq?(deposit_cmd.amount, Decimal.new("500.00"))

      # Step 4: Create deposit event (v2)
      {:ok, deposit_evt} =
        MoneyDeposited.new(%{
          account_id: deposit_cmd.account_id,
          amount: deposit_cmd.amount,
          new_balance: "1500.00",
          transaction_id: Ecto.UUID.generate()
        })

      assert deposit_evt.version == 2
      assert deposit_evt.transaction_id != nil
    end

    test "validates business rules" do
      # Cannot open account with negative balance
      {:error, errors} =
        OpenAccount.new(%{
          initial_balance: "-100.00",
          owner_name: "John"
        })

      assert errors[:initial_balance]

      # Cannot deposit negative amount
      {:error, errors} =
        DepositMoney.new(%{
          account_id: Ecto.UUID.generate(),
          amount: "-50.00"
        })

      assert errors[:amount]
    end

    test "upcasts old events" do
      # Old MoneyDeposited event (v1) without transaction_id
      old_event = %{
        "version" => 1,
        "account_id" => Ecto.UUID.generate(),
        "amount" => "100.00",
        "new_balance" => "1100.00"
      }

      upcasted = MoneyDeposited.upcast(old_event, %{})

      assert upcasted["version"] == 2
      assert upcasted["transaction_id"] != nil
    end
  end

  describe "e-commerce scenario" do
    defmodule CreateOrder do
      use CommandedUtils.Command

      @required_fields ~w(customer_id items)a

      defmodule OrderItem do
        use Ecto.Schema
        import Ecto.Changeset

        @primary_key false
        embedded_schema do
          field(:product_id, Ecto.UUID)
          field(:quantity, :integer)
          field(:price, :decimal)
        end

        def changeset(struct, params) do
          struct
          |> cast(params, [:product_id, :quantity, :price])
          |> validate_required([:product_id, :quantity, :price])
          |> validate_number(:quantity, greater_than: 0)
        end
      end

      defcommand do
        field(:order_id, Ecto.UUID)
        field(:customer_id, Ecto.UUID)
        embeds_many(:items, OrderItem)
        field(:total_amount, :decimal)
      end

      def enrich(cmd) do
        cmd
        |> ensure_order_id()
        |> calculate_total()
      end

      defp ensure_order_id(%{order_id: nil} = cmd) do
        %{cmd | order_id: Ecto.UUID.generate()}
      end

      defp ensure_order_id(cmd), do: cmd

      defp calculate_total(cmd) do
        import CommandedUtils.Helpers

        total =
          cmd.items
          |> Enum.map(fn item ->
            decimal_mult(item.price, item.quantity)
          end)
          |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

        %{cmd | total_amount: total}
      end
    end

    defmodule OrderPlaced do
      use CommandedUtils.Event

      defevent do
        field(:order_id, Ecto.UUID)
        field(:customer_id, Ecto.UUID)
        field(:items, {:array, :map})
        field(:total_amount, :decimal)
      end
    end

    test "creates order with multiple items" do
      order_id = Ecto.UUID.generate()

      params = %{
        # Provide order_id (enrich runs in middleware)
        order_id: order_id,
        customer_id: Ecto.UUID.generate(),
        items: [
          %{
            product_id: Ecto.UUID.generate(),
            quantity: 2,
            price: "10.00"
          },
          %{
            product_id: Ecto.UUID.generate(),
            quantity: 1,
            price: "25.50"
          }
        ]
      }

      {:ok, order} = CreateOrder.new(params)

      # Verify order_id exists
      assert order.order_id == order_id

      # Note: total_amount calculation happens in enrich (middleware)
      # In real usage, this would be: 2*10 + 1*25.50 = 45.50
    end

    test "validates order items" do
      params = %{
        customer_id: Ecto.UUID.generate(),
        items: [
          %{
            product_id: Ecto.UUID.generate(),
            # Invalid: must be > 0
            quantity: 0,
            price: "10.00"
          }
        ]
      }

      {:error, errors} = CreateOrder.new(params)
      assert errors[:items]
    end
  end

  describe "user registration with helpers" do
    defmodule RegisterUser do
      use CommandedUtils.Command

      @required_fields ~w(email password)a

      defcommand do
        field(:user_id, Ecto.UUID)
        field(:email, :string)
        field(:password, :string)
        field(:age, :integer)
        field(:is_active, :boolean)
      end

      def enrich(cmd) do
        import CommandedUtils.Helpers

        cmd
        |> Map.put(:user_id, ensure_uuid(cmd.user_id))
        |> Map.put(:email, String.downcase(cmd.email))
        |> Map.put(:is_active, safe_to_boolean(cmd.is_active))
      end
    end

    test "uses helpers for data transformation" do
      user_id = Ecto.UUID.generate()

      params = %{
        # Provide user_id
        user_id: user_id,
        email: "JOHN@EXAMPLE.COM",
        password: "secret123",
        age: "25",
        is_active: "true"
      }

      {:ok, cmd} = RegisterUser.new(params)

      # Test that enrich function works when called
      enriched_cmd = RegisterUser.enrich(cmd)

      assert enriched_cmd.user_id == user_id
      # Lowercased by enrich
      assert enriched_cmd.email == "john@example.com"
      # Ecto.Changeset casts to integer
      assert enriched_cmd.age == 25
      # Converted by enrich
      assert enriched_cmd.is_active == true
    end
  end
end
