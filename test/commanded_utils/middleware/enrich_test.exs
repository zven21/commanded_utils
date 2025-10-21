defmodule CommandedUtils.Middleware.EnrichTest do
  use ExUnit.Case, async: true

  alias CommandedUtils.Middleware.Enrich
  alias Commanded.Middleware.Pipeline

  defmodule EnrichableCommand do
    use CommandedUtils.Command

    defcommand do
      field(:id, Ecto.UUID)
      field(:name, :string)
    end

    def enrich(cmd) do
      %{cmd | id: cmd.id || Ecto.UUID.generate()}
    end
  end

  defmodule CommandWithOkTuple do
    use CommandedUtils.Command

    defcommand do
      field(:value, :string)
    end

    def enrich(cmd) do
      {:ok, %{cmd | value: String.upcase(cmd.value)}}
    end
  end

  defmodule FailingCommand do
    use CommandedUtils.Command

    defcommand do
      field(:value, :string)
    end

    def enrich(_cmd) do
      {:error, :validation_failed}
    end
  end

  defmodule PlainCommand do
    use CommandedUtils.Command

    defcommand do
      field(:value, :string)
    end

    # No enrich function defined
  end

  defmodule OrderCommand do
    use CommandedUtils.Command

    defcommand do
      field(:order_id, Ecto.UUID)
      field(:items, {:array, :map})
      field(:total, :decimal)
    end

    def enrich(cmd) do
      cmd
      |> ensure_order_id()
      |> calculate_total()
      |> validate()
    end

    defp ensure_order_id(%{order_id: nil} = cmd) do
      %{cmd | order_id: Ecto.UUID.generate()}
    end

    defp ensure_order_id(cmd), do: cmd

    defp calculate_total(cmd) do
      total =
        cmd.items
        |> Enum.map(& &1["price"])
        |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

      %{cmd | total: total}
    end

    defp validate(%{items: []} = _cmd) do
      {:error, :no_items}
    end

    defp validate(cmd), do: {:ok, cmd}
  end

  describe "function-based enrichment" do
    test "enriches command before dispatch" do
      command = %EnrichableCommand{name: "Test"}
      pipeline = %Pipeline{command: command, metadata: %{}}

      enriched = Enrich.before_dispatch(pipeline)

      assert enriched.command.id != nil
      assert enriched.command.name == "Test"
    end

    test "returns {:ok, command} tuple" do
      command = %CommandWithOkTuple{value: "test"}
      pipeline = %Pipeline{command: command, metadata: %{}}

      enriched = Enrich.before_dispatch(pipeline)

      assert enriched.command.value == "TEST"
    end

    test "halts on {:error, reason}" do
      command = %FailingCommand{value: "test"}
      pipeline = %Pipeline{command: command, metadata: %{}}

      enriched = Enrich.before_dispatch(pipeline)

      assert enriched.halted == true
      assert enriched.response == {:error, :validation_failed}
    end
  end

  describe "non-enrichable commands" do
    test "passes through commands without enrichment" do
      command = %PlainCommand{value: "test"}
      pipeline = %Pipeline{command: command, metadata: %{}}

      result = Enrich.before_dispatch(pipeline)

      assert result.command == command
      assert result.halted != true
    end
  end

  describe "complex enrichment" do
    test "performs multi-step enrichment" do
      command = %OrderCommand{
        items: [
          %{"price" => Decimal.new("10.00")},
          %{"price" => Decimal.new("20.00")}
        ]
      }

      pipeline = %Pipeline{command: command, metadata: %{}}
      enriched = Enrich.before_dispatch(pipeline)

      assert enriched.command.order_id != nil
      assert Decimal.eq?(enriched.command.total, Decimal.new("30.00"))
    end

    test "halts when validation fails" do
      command = %OrderCommand{items: []}
      pipeline = %Pipeline{command: command, metadata: %{}}

      enriched = Enrich.before_dispatch(pipeline)

      assert enriched.halted == true
      assert enriched.response == {:error, :no_items}
    end
  end
end
