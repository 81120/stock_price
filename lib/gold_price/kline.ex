defmodule GoldPrice.Kline do
  @enforce_keys [
    :symbol,
    :ival,
    :open_time,
    :close_time,
    :o,
    :h,
    :l,
    :c,
    :base_volume,
    :quote_volume,
    :trades,
    :taker_buy_base,
    :taker_buy_quote,
    :closed
  ]

  defstruct @enforce_keys

  @type t :: %__MODULE__{
          symbol: String.t(),
          ival: String.t(),
          open_time: integer(),
          close_time: integer(),
          o: float(),
          h: float(),
          l: float(),
          c: float(),
          base_volume: float(),
          quote_volume: float(),
          trades: integer(),
          taker_buy_base: float(),
          taker_buy_quote: float(),
          closed: boolean()
        }
end
