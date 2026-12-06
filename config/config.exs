import Config

config :gold_price,
  db_path: "gold_price.duckdb",
  port: 8080,
  spot_code: "JO_92233",
  kline_symbols: [
    "XAUTUSDT",
    "BTCUSDT",
    "ETHUSDT",
    "QQQBUSDT",
    "SPYBUSDT",
    "NVDABUSDT",
    "ANTBUSDT"
  ],
  kline_ival: "1m",
  binance_ws_host: "data-stream.binance.vision",
  binance_rest_host: "data-api.binance.vision"

config :gold_price, GoldPrice.Scheduler,
  jobs: [
    {{:extended, "*/30 * * * * *"}, {GoldPrice.Jobs, :fetch_spot, []}},
    {{:extended, "*/30 * * * * *"}, {GoldPrice.Jobs, :record_premium, []}}
  ]

config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: []

import_config "#{config_env()}.exs"
