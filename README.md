# gold_price (Elixir)

Elixir port of the OCaml `gold_price` tracker, with DuckDB as the store.

Track spot gold, XAUT (Tether Gold), BTC, and ETH into DuckDB, with a live web dashboard.

- Polls live gold spot quotes from the upstream API used by cngold.org every 30 seconds on a Quantum cron schedule.
- Streams 1-minute klines for XAUTUSDT, BTCUSDT, ETHUSDT, QQQBUSDT, SPYBUSDT, NVDABUSDT, and ANTBUSDT from Binance over a single combined WebSocket, with REST backfill of the last 3 days.
- Records XAUT/spot premium snapshots alongside the raw prices.
- Stores everything in a local DuckDB database (`gold_price.duckdb`).
- Serves a self-contained dashboard (React + ECharts) on `http://127.0.0.1:8080` with time-range selection (3h/8h/24h/7d/30d/all).

## Architecture

```
api.jijinhao.com ──cron 30s──┐
                             │
Binance WebSocket ──klines───┼──▶ DuckDB (gold_price.duckdb) ──▶ HTTP dashboard :8080
                             │
Binance REST (backfill) ─────┘
```

- **Backend** — Elixir (Erlang/OTP 29+): Req (HTTP), WebSockex (WebSocket), Quantum (cron scheduling), Duckdbex (DuckDB NIF), Plug + Bandit (HTTP server).
- **Frontend** — Vite + React 19 + ECharts in [`web/`](web/), bundled into a single self-contained `index.html` served from `priv/static/`.

## Getting started

```sh
mix deps.get
mix run --no-halt

# Then open http://127.0.0.1:8080
```

The application polls the upstream quote API, streams Binance klines, and serves the dashboard.

## Make targets

| Target           | Description                                                       |
| ---------------- | ----------------------------------------------------------------- |
| `make dev`       | Run the dashboard server on `http://127.0.0.1:8080`                |
| `make test`      | Run tests (`mix test`)                                             |
| `make web-build` | Build the frontend into `priv/static/index.html` (self-contained)  |
| `make web-dev`   | Vite dev server on `:5173` (proxies `/api` to the server on `:8080`) |
| `make lint`      | Format-check Elixir (`mix format --check-formatted`) + frontend lint |

## HTTP API

| Endpoint                     | Description                                        |
| ---------------------------- | -------------------------------------------------- |
| `GET /`                      | The dashboard page                                  |
| `GET /api/quotes`            | Stored spot quotes (`?points=N&since=MS`)           |
| `GET /api/klines?symbol=S`   | Stored 1-minute klines (`?points=N&since=MS`)       |
| `GET /api/premium`           | Stored XAUT/spot premium snapshots (`?points=N&since=MS`) |

## Configuration

All settings live in `config/config.exs`: `db_path`, `port`, `spot_code`,
`kline_symbols`, `kline_ival`, plus the cron schedules under
`config :gold_price, GoldPrice.Scheduler`. Second-granularity expressions use
the `{:extended, "*/30 * * * * *"}` form (seconds first).

## Development

```sh
mix test          # ExUnit tests
make web-dev      # Vite on :5173, proxies /api to the server on :8080
make dev          # in another terminal: backend on :8080
```

## Project layout

```
lib/gold_price/
  application.ex    Supervision tree
  store.ex          DuckDB persistence
  fetcher.ex        Upstream quote API client
  binance.ex        Binance REST klines + backfill
  binance_ws.ex     Binance combined WebSocket stream
  scheduler.ex      Quantum cron scheduler
  jobs.ex           Scheduled business actions
  web.ex            HTTP dashboard + JSON API (Plug)
web/                React + ECharts frontend (Vite, single-file build)
priv/static/        Embedded dashboard bundle
```
