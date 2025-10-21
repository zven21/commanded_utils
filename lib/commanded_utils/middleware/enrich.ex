defmodule CommandedUtils.Middleware.Enrich do
  @moduledoc """
  Command enrichment middleware for Commanded.

  This middleware calls the enrichment logic before dispatching commands.
  It supports two approaches:

  ## Function-based (Recommended)

  Simply define an `enrich/1` function in your command module:

      defmodule CreateUser do
        use CommandedUtils.Command

        defcommand do
          field :user_id, Ecto.UUID
          field :email, :string
        end

        def enrich(cmd) do
          %{cmd | user_id: cmd.user_id || Ecto.UUID.generate()}
        end
      end

  The enrich function can return:
  - `{:ok, command}` - Success
  - `{:error, reason}` - Validation failed, command won't be dispatched
  - `command` - Success (will be wrapped in `{:ok, command}`)

  ## Protocol-based (Advanced)

  Implement the `CommandedUtils.Middleware.Enrichable` protocol:

      defimpl CommandedUtils.Middleware.Enrichable, for: CreateUser do
        def enrich(cmd, metadata) do
          {:ok, %{cmd | user_id: Ecto.UUID.generate()}}
        end
      end

  ## Setup

  Add to your router:

      defmodule MyApp.Router do
        use Commanded.Commands.Router

        middleware CommandedUtils.Middleware.Enrich

        dispatch CreateUser, to: UserAggregate
      end
  """

  @behaviour Commanded.Middleware

  import Commanded.Middleware.Pipeline

  alias Commanded.Middleware.Pipeline
  alias CommandedUtils.Middleware.Enrichable

  @doc false
  def before_dispatch(%Pipeline{command: command} = pipeline) do
    cond do
      # Check for enrich/1 function (recommended approach)
      function_exported?(command.__struct__, :enrich, 1) ->
        enrich_with_function(pipeline)

      # Check for Enrichable protocol implementation
      Enrichable.impl_for(command) != Enrichable.Any ->
        enrich_with_protocol(pipeline)

      # No enrichment needed
      true ->
        pipeline
    end
  end

  @doc false
  def after_dispatch(pipeline), do: pipeline

  @doc false
  def after_failure(pipeline), do: pipeline

  defp enrich_with_function(%Pipeline{command: command} = pipeline) do
    case apply(command.__struct__, :enrich, [command]) do
      {:ok, enriched_command} ->
        %Pipeline{pipeline | command: enriched_command}

      {:error, reason} ->
        pipeline
        |> respond({:error, reason})
        |> halt

      enriched_command ->
        # Allow returning bare command (no tuple)
        %Pipeline{pipeline | command: enriched_command}
    end
  end

  defp enrich_with_protocol(%Pipeline{command: command, metadata: metadata} = pipeline) do
    case Enrichable.enrich(command, metadata) do
      {:ok, enriched_command} ->
        %Pipeline{pipeline | command: enriched_command}

      {:error, reason} ->
        pipeline
        |> respond({:error, reason})
        |> halt
    end
  end
end
