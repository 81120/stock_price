defmodule GoldPrice.Premium do
  @enforce_keys [:t, :xaut, :spot, :premium, :premium_pct]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          t: integer(),
          xaut: float(),
          spot: float(),
          premium: float(),
          premium_pct: float()
        }
end
