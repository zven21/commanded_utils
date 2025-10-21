# Test configuration
import Config

# Disable protocol consolidation for tests
config :elixir, :protocols_consolidated, false

# Disable Jason protocol consolidation
config :jason, :json_library, Jason
config :jason, :json_decoder, Jason
