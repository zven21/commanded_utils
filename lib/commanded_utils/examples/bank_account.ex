defmodule CommandedUtils.Examples.BankAccount do
  @moduledoc """
  A complete example of a bank account aggregate using Commanded Utils.

  This demonstrates:
  - Type-safe commands and events
  - Command enrichment
  - Event versioning
  - Projectors with error handling
  """

  defmodule Commands do
    @moduledoc "Bank account commands"

    defmodule OpenAccount do
      use CommandedUtils.Command

      @required_fields ~w(account_id initial_balance)a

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
      use CommandedUtils.Command

      @required_fields ~w(account_id amount)a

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

    defmodule WithdrawMoney do
      use CommandedUtils.Command

      @required_fields ~w(account_id amount)a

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
  end

  defmodule Events do
    @moduledoc "Bank account events"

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

      # Version 2 adds transaction_id
      defevent version: 2 do
        field(:account_id, Ecto.UUID)
        field(:amount, :decimal)
        field(:new_balance, :decimal)
        field(:transaction_id, Ecto.UUID)
      end

      # Upgrade v1 events to v2
      def upcast(%{"version" => 1} = params, _metadata, 2) do
        Map.put(params, "transaction_id", Ecto.UUID.generate())
      end

      def upcast(params, _metadata, 1), do: params
    end

    defmodule MoneyWithdrawn do
      use CommandedUtils.Event

      defevent do
        field(:account_id, Ecto.UUID)
        field(:amount, :decimal)
        field(:new_balance, :decimal)
      end
    end
  end

  defmodule Aggregate do
    @moduledoc "Bank account aggregate"

    use CommandedUtils.Type

    alias CommandedUtils.Examples.BankAccount.{Commands, Events}
    alias CommandedUtils.Helpers

    deftype do
      field :account_id, Ecto.UUID
      field :balance, :decimal
      field :owner_name, :string
    end

    # Command handlers
    def execute(%__MODULE__{account_id: nil}, %Commands.OpenAccount{} = cmd) do
      %Events.AccountOpened{
        account_id: cmd.account_id,
        initial_balance: cmd.initial_balance,
        owner_name: cmd.owner_name
      }
    end

    def execute(%__MODULE__{}, %Commands.OpenAccount{}) do
      {:error, :account_already_opened}
    end

    def execute(%__MODULE__{balance: balance} = account, %Commands.DepositMoney{} = cmd) do
      new_balance = Helpers.decimal_add(balance, cmd.amount)

      %Events.MoneyDeposited{
        account_id: account.account_id,
        amount: cmd.amount,
        new_balance: new_balance,
        transaction_id: Ecto.UUID.generate()
      }
    end

    def execute(%__MODULE__{balance: balance} = account, %Commands.WithdrawMoney{} = cmd) do
      new_balance = Helpers.decimal_sub(balance, cmd.amount)

      if Helpers.decimal_lt_zero?(new_balance) do
        {:error, :insufficient_funds}
      else
        %Events.MoneyWithdrawn{
          account_id: account.account_id,
          amount: cmd.amount,
          new_balance: new_balance
        }
      end
    end

    # State mutators
    def apply(%__MODULE__{}, %Events.AccountOpened{} = evt) do
      %__MODULE__{
        account_id: evt.account_id,
        balance: Helpers.safe_to_decimal(evt.initial_balance),
        owner_name: evt.owner_name
      }
    end

    def apply(%__MODULE__{} = account, %Events.MoneyDeposited{} = evt) do
      %{account | balance: Helpers.safe_to_decimal(evt.new_balance)}
    end

    def apply(%__MODULE__{} = account, %Events.MoneyWithdrawn{} = evt) do
      %{account | balance: Helpers.safe_to_decimal(evt.new_balance)}
    end
  end

  # Note: In a real application, you would also define:
  # - Router to dispatch commands
  # - Projector to build read models
  # - Process manager for complex workflows
end
