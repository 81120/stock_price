# AGENTS.md

Guidance for working in this Elixir project (`gold_price`).

## Project layout

- `lib/gold_price/` — the application: `store.ex` (DuckDB persistence), `fetcher.ex` (upstream quote API client), `quote.ex` (quote parsing), `binance.ex` (Binance REST klines/backfill), `binance_ws.ex` (Binance combined WebSocket), `scheduler.ex` (Quantum cron scheduler), `jobs.ex` (scheduled business actions), `web.ex` (Plug dashboard + JSON API), `application.ex` (supervision tree).
- `test/` — ExUnit tests, organized by module (`test/gold_price/*_test.exs`).
- `web/` — Vite + React front-end; the built bundle is served from `priv/static/index.html`.
- `config/` — compile-time config per Mix env; all knobs live in `config/config.exs`.

## Required rules

1. Do not write any comments in code. No `# ...` comments, no `@doc`/`@moduledoc` essays — code must be self-explanatory (one-line `@moduledoc` summaries are fine).
2. Formatting is governed by `.formatter.exs` (line length 80). Run `mix format` after edits; never hand-align code against the formatter.
3. Follow project conventions: structs for data (`Quote`, `Kline`, `Premium`), `{:ok, _} | {:error, reason}` tuples for fallible operations, no exceptions on expected failure paths.
4. Read settings via `Application.get_env(:gold_price, ...)` / `fetch_env!` so `config/config.exs` stays the single source of truth.
5. After updating code, make sure all checks pass before finishing:
   ```
   mix compile --warnings-as-errors
   mix format --check-formatted
   mix test --no-start
   ```
   Fix every error/warning the build reports. For front-end changes also run `make lint` and `make web-build`.

## Build commands

- `make dev` — run the dashboard server on `127.0.0.1:8080`.
- `mix test --no-start` — run ExUnit tests; `--no-start` keeps the supervision tree down, tests start `Store` themselves (in-memory via `db_path: nil`).
- `make web-build` — build the Vite + React front-end into `priv/static/index.html`.
- `make web-dev` — Vite dev server on `:5173` (proxies `/api` to `:8080`).

## Conventions

- Scheduling lives in `config/config.exs` as Quantum cron jobs (`config :gold_price, GoldPrice.Scheduler`); second-granularity expressions must use the `{:extended, "*/30 * * * * *"}` tuple form — a bare `"*/30 * * * * *"` string parses minute-first and fires every 30 minutes. Business actions are plain functions in `GoldPrice.Jobs`, never self-scheduling GenServers with `Process.send_after`.
- Errors: return `{:error, reason}` tuples instead of raising; log-and-continue in pollers (`Logger.warning`), fail fast only in `Store.init`.
- Timestamps are milliseconds since the Unix epoch, stored as DuckDB `BIGINT` (Elixir `integer`).
- SQL lives in `store.ex` as named `@..._sql` module attributes; prepared statements are created once in `Store.init` for the hot insert paths, ad-hoc `Duckdbex.query/3` for reads.
- DuckDB is not SQLite: sequences instead of `AUTOINCREMENT`, `//` integer division, `QUALIFY`/`arg_min`/`arg_max` for bucket thinning, and `CAST($n AS BIGINT)` on prepared-statement parameters that appear only in `GROUP BY`/`QUALIFY` (type inference fails otherwise). Watch out for `SUM(BIGINT)` overflowing into HUGEINT — cast back to `BIGINT`.
- Batch kline upserts run inside `BEGIN`/`COMMIT` on the single `Store` GenServer; all Store callers go through its public API, never raw `GenServer.call`.
- The HTTP API JSON shapes (`/api/quotes`, `/api/klines`, `/api/premium`) are consumed by `web/src` — keep field names (`showName`, `fetchedAt`, `premiumPct`, `t`/`ct`/`o`/`h`/`l`/`c`/`v`/`closed`) exactly in sync, and keep all series sorted chronologically ascending (oldest first) — the frontend takes the last element as the latest value.
- The dashboard bundle is read from `priv/static/index.html` on every request in `GoldPrice.Web`; rebuild the frontend (`make web-build`) when `web/` changes.
- `mix test --no-start` boots no supervision tree (`--no-start`); tests start `Store` themselves (in-memory via `db_path: nil`).
