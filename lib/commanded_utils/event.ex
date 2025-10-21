defmodule CommandedUtils.Event do
  @moduledoc """
  Adds the `defevent` macro for defining domain events.

  Events represent facts that have happened in your system.
  They include built-in versioning support for event evolution.

  ## Basic Usage

      defmodule UserCreated do
        use CommandedUtils.Event

        defevent do
          field :user_id, Ecto.UUID
          field :email, :string
          field :name, :string
        end
      end

  ## Event Versioning

  Events can evolve over time. Use the `version` option to specify the current version:

      defmodule UserCreated do
        use CommandedUtils.Event

        defevent version: 2 do
          field :user_id, Ecto.UUID
          field :email, :string
          field :name, :string
          field :phone, :string  # Added in version 2
        end

        # Define how to upgrade from v1 to v2
        def upcast(%{"version" => 1} = params, _metadata, 2) do
          params
          |> Map.put("phone", nil)
        end

        # Version 1 events don't need upgrading to v1
        def upcast(params, _metadata, 1), do: params
      end

  ## Automatic Upcasting

  The library provides automatic recursive upcasting:

      # Old event (v1) from event store
      %{"version" => 1, "user_id" => "...", "email" => "...", "name" => "..."}

      # Automatically upcasted to v2 when read
      %UserCreated{version: 2, user_id: "...", email: "...", name: "...", phone: nil}

  ## Including Optional Fields

      use CommandedUtils.Event, include: [:tenant_id]

      defevent do
        # tenant_id is automatically included
        field :user_id, Ecto.UUID
      end
  """

  import CommandedUtils.Type, only: [deftype: 1]

  @doc """
  Defines an event struct with versioning support.
  """
  defmacro defevent(opts \\ [], do: block) do
    quote do
      @version Keyword.get(unquote(opts), :version, 1)

      deftype do
        # Version is always included for upcasting
        # (already in deftype, but we ensure it has the right default)
        unquote(block)
      end

      # Override the new function to set the correct version
      def new(params) do
        case super(params) do
          {:ok, struct} -> {:ok, %{struct | version: @version}}
          error -> error
        end
      end

      defoverridable new: 1

      @doc """
      Upcasts event parameters to the current version.

      This is called automatically by Commanded when reading events from the store.
      """
      def upcast(params, metadata) do
        params
        |> Map.put_new("version", 1)
        |> upcast_params(metadata)
      end

      defp upcast_params(%{"version" => @version} = params, _metadata) do
        params
      end

      defp upcast_params(%{"version" => version} = params, metadata) do
        params
        |> upcast(metadata, version + 1)
        |> Map.put("version", version + 1)
        |> upcast_params(metadata)
      end
    end
  end

  @doc false
  defmacro __using__(opts) do
    quote do
      use CommandedUtils.Type, unquote(opts)
      import CommandedUtils.Event, only: [defevent: 1, defevent: 2]

      @doc """
      Default upcast implementation - no transformation needed for version 1.
      Override this to define version-specific transformations.
      """
      def upcast(params, _metadata, 1), do: params

      defoverridable upcast: 3
    end
  end
end
