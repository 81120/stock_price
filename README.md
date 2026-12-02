# gold_price

Track spot gold, XAUT (Tether Gold), BTC, and ETH into SQLite, with a live web dashboard.

- Polls live gold spot quotes from the upstream API used by cngold.org every 30 seconds.
- Streams 1-minute klines for XAUTUSDT, BTCUSDT, ETHUSDT, QQQBUSDT, SPYBUSDT, NVDABUSDT, and ANTBUSDT from Binance over a single combined WebSocket, with REST backfill of the last 3 days.
- Records XAUT/spot premium snapshots alongside the raw prices.
- Stores everything in a local SQLite database (`gold_price.db`).
- Serves a self-contained dashboard (React + ECharts) on `http://127.0.0.1:8080` with time-range selection (3h/8h/24h/7d/30d/all).

## Architecture

```
api.jijinhao.com ──poll 30s──┐
                             │
Binance WebSocket ──klines───┼──▶ SQLite (gold_price.db) ──▶ HTTP dashboard :8080
                             │
Binance REST (backfill) ─────┘
```

- **Backend** — OCaml 5.2+, built with Jane Street Core, Eio, Cohttp, TLS, and SQLite3.
- **Frontend** — Vite + React 19 + ECharts in [`web/`](web/), bundled into a single
  self-contained `web/dist/index.html` that is embedded into the OCaml binary at
  build time (see the `dashboard.ml` rule in [`lib/dune`](lib/dune)).

## Prerequisites

- OCaml >= 5.2 with [opam](https://opam.ocaml.org)
- Node.js with npm (for the frontend)

## Getting started

```sh
# Install OCaml dependencies
opam install --deps-only .

# Build and run (frontend + backend)
make dev

# Then open http://127.0.0.1:8080
```

The binary polls the upstream quote API, streams Binance klines, and serves the
dashboard, printing a dashboard URL on startup.

## Make targets

| Target        | Description                                                          |
| ------------- | -------------------------------------------------------------------- |
| `make build`  | Full production build: frontend bundle, then dune (which embeds it)  |
| `make dev`    | Build and run the dashboard server on `http://127.0.0.1:8080`        |
| `make web-build` | Build the frontend into `web/dist/index.html` (self-contained)    |
| `make web-dev`   | Vite dev server on `:5173` (proxies `/api` to the server on `:8080`) |
| `make lint`   | Lint (oxlint) and format-check (oxfmt) the frontend                  |

## HTTP API

| Endpoint                     | Description                                        |
| ---------------------------- | -------------------------------------------------- |
| `GET /`                      | The dashboard page                                 |
| `GET /api/quotes`            | Stored spot quotes (`?points=N&since=MS`)          |
| `GET /api/klines?symbol=S`   | Stored 1-minute klines (`?points=N&since=MS`)      |
| `GET /api/premium`           | Stored XAUT/spot premium snapshots (`?points=N&since=MS`) |

## Development

```sh
# Run OCaml inline tests
dune runtest

# Frontend development with hot reload
make web-dev   # Vite on :5173, proxies /api to the OCaml server
make dev       # in another terminal: backend on :8080
```

## Project layout

```
bin/    Entry point: polling, WebSocket, and premium loops
lib/    Core library: fetch, binance, binance_ws, ws, tlsx, store, quote, web
web/    React + ECharts frontend (Vite, single-file build)
```
