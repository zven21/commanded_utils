defmodule CommandedUtils.Middleware.EnrichableBehaviour do
  @moduledoc """
  Behaviour for enrichable commands.

  This behaviour is optional - if you prefer a simpler approach,
  just define an `enrich/1` function in your command module and
  use `CommandedUtils.Middleware.Enrich`.

  ## Behaviour-based Enrichment (Optional)

      defimpl CommandedUtils.Middleware.Enrichable, for: CreateUser do
        def enrich(cmd, _metadata) do
          {:ok, %{cmd | user_id: cmd.user_id || Ecto.UUID.generate()}}
        end
      end

  ## Function-based Enrichment (Recommended)

      defmodule CreateUser do
        use CommandedUtils.Command

        def enrich(cmd) do
          %{cmd | user_id: cmd.user_id || Ecto.UUID.generate()}
        end
      end

  The function-based approach is simpler and recommended for most use cases.
  """

  @doc """
  Enriches a command before it's dispatched to an aggregate.

  Should return:
  - `{:ok, enriched_command}` on success
  - `{:error, reason}` if enrichment fails
  """
  @callback enrich(command :: struct(), metadata :: map()) ::
              {:ok, struct()} | {:error, term()}

  @optional_callbacks enrich: 2
end

defprotocol CommandedUtils.Middleware.Enrichable do
  @moduledoc false
  @fallback_to_any true

  @doc """
  Enrich a command with additional data.
  """
  def enrich(command, metadata)
end

defimpl CommandedUtils.Middleware.Enrichable, for: Any do
  @moduledoc false

  def enrich(command, _metadata), do: {:ok, command}
end
