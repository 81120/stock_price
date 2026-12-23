# gold_price (Erlang)

Pure Erlang port of the gold price tracker, with SQLite as the store.

Track spot gold, XAUT (Tether Gold), BTC, and ETH into SQLite, with a live web dashboard.

- Polls live gold spot quotes from the upstream API used by cngold.org every 30 seconds.
- Streams 1-minute klines for XAUTUSDT, BTCUSDT, ETHUSDT, QQQBUSDT, SPYBUSDT, NVDABUSDT, and ANTBUSDT from Binance over a single combined WebSocket, with REST backfill of the last 3 days.
- Records XAUT/spot premium snapshots alongside the raw prices.
- Stores everything in a local SQLite database (`gold_price.sqlite3`).
- Serves a self-contained dashboard (React + ECharts) on `http://127.0.0.1:8080` with time-range selection (3h/8h/24h/7d/30d/all).

## Architecture

```
api.jijinhao.com ──every 30s──┐
                              │
Binance WebSocket ──klines────┼──▶ SQLite (gold_price.sqlite3) ──▶ HTTP dashboard :8080
                              │
Binance REST (backfill) ──────┘
```

- **Backend** — Pure Erlang (OTP 29+): httpc (HTTP), gun (WebSocket), esqlite (SQLite NIF), cowboy (HTTP server), built with rebar3.
- **Frontend** — Vite + React 19 + ECharts in [`web/`](web/), bundled into a single self-contained `index.html` served from `priv/static/`.

## Getting started

```sh
rebar3 get-deps
rebar3 shell

# Then open http://127.0.0.1:8080
```

The application polls the upstream quote API, streams Binance klines, and serves the dashboard.

## Make targets

| Target           | Description                                                       |
| ---------------- | ----------------------------------------------------------------- |
| `make dev`       | Run the dashboard server on `http://127.0.0.1:8080`                |
| `make test`      | Run tests (`rebar3 eunit`)                                         |
| `make web-build` | Build the frontend into `priv/static/index.html` (self-contained)  |
| `make web-dev`   | Vite dev server on `:5173` (proxies `/api` to the server on `:8080`) |
| `make format`    | Format Erlang sources with erlfmt                                  |
| `make lint`      | Elvis style lint (naming, complexity, structure, best practices)  |
| `make eqwalizer` | eqWAlizer type analysis via ELP (`elp`)                            |
| `make xref`      | Cross-reference checks (undefined/deprecated calls)                |
| `make cover`     | EUnit + coverage report in `_build/test/cover/index.html`          |
| `make check`     | Format check + compile + eunit + lint + eqwalizer + xref           |
| `make release`   | Assemble a self-contained release in `_build/default/rel/gold_price` |
| `make web-lint`  | Lint and format-check the front-end                                |

## HTTP API

| Endpoint                     | Description                                        |
| ---------------------------- | -------------------------------------------------- |
| `GET /`                      | The dashboard page                                  |
| `GET /api/quotes`            | Stored spot quotes (`?points=N&since=MS`)           |
| `GET /api/klines?symbol=S`   | Stored 1-minute klines (`?points=N&since=MS`)       |
| `GET /api/premium`           | Stored XAUT/spot premium snapshots (`?points=N&since=MS`) |

## Configuration

All settings live in `config/sys.config` under `gold_price`: `db_path`, `port`,
`spot_code`, `kline_symbols`, `kline_ival`, `binance_ws_host`,
`binance_rest_host`, plus scheduled jobs under `scheduler_jobs` as
`{interval_ms, {module, function, args}}` tuples.

## Development

```sh
rebar3 eunit       # EUnit tests
make web-dev       # Vite on :5173, proxies /api to the server on :8080
make dev           # in another terminal: backend on :8080
```

## Project layout

```
src/
  gold_price.erl       Config helpers (Application env)
  gold_price_app.erl   Supervision tree + cowboy listener
  gold_sup.erl         Top-level supervisor
  gold_store.erl       SQLite persistence
  gold_quote.erl       Spot quote parsing
  gold_fetcher.erl     Upstream quote API client
  gold_binance.erl     Binance REST klines + backfill
  gold_binance_ws.erl  Binance combined WebSocket stream
  gold_scheduler.erl   Interval-based job scheduler
  gold_jobs.erl        Scheduled business actions
  gold_json.erl        JSON payload builders for the API
  gold_web.erl         HTTP dashboard + JSON API (cowboy)
  gold_sup.erl         Root supervisor (listener, store, stream, tasks)
  gold_task_sup.erl    Dynamic supervisor for background tasks
  gold_task.erl        One supervised {M, F, A} task with logging
src/gold_types.erl   Shared native records (quote, quote_sample, kline, premium)
web/                   React + ECharts frontend (Vite, single-file build)
priv/static/           Embedded dashboard bundle
```
