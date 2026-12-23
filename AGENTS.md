# AGENTS.md

Guidance for working in this pure Erlang project (`gold_price`).

## Project layout

- `src/` — the application: `gold_store.erl` (SQLite persistence), `gold_quote.erl` (quote parsing), `gold_fetcher.erl` (upstream quote API client), `gold_binance.erl` (Binance REST klines/backfill), `gold_binance_ws.erl` (Binance combined WebSocket via gun), `gold_scheduler.erl` (interval job scheduler), `gold_jobs.erl` (scheduled business actions), `gold_json.erl` (API JSON payloads), `gold_web.erl` (cowboy dashboard + JSON API), `gold_price_app.erl` (application entry), `gold_sup.erl` (root supervisor), `gold_task_sup.erl`/`gold_task.erl` (supervised background tasks), `gold_http.erl` (httpc + TLS helpers).
- `src/gold_types.erl` — shared native records (`#quote{}`, `#kline{}`, `#premium{}`) exported via `-export_record/1`;
  consumers pull them in with `-import_record(gold_types, [...])`.
- `test/` — EUnit tests, organized by module (`test/gold_*_tests.erl`).
- `web/` — Vite + React front-end; the built bundle is served from `priv/static/index.html`.
- `config/sys.config` — runtime config; all knobs live here.

## Required rules

1. Do not write any comments in code. No `%% ...` comments, no `@doc` essays — code must be self-explanatory (one-line `-moduledoc` summaries are fine).
2. Formatting is governed by erlfmt (print width 80, configured in `rebar.config`). Run `rebar3 fmt -w` after edits; never hand-align code against the formatter.
3. Follow project conventions: records for data (`quote`, `kline`, `premium`), `{ok, _} | {error, reason}` tuples for fallible operations, no exceptions on expected failure paths.
4. Read settings via `gold_price:env/1,2` (thin wrapper over `application:get_env`) so `config/sys.config` stays the single source of truth.
5. After updating code, make sure all checks pass before finishing:
   ```
   rebar3 fmt -c
   rebar3 compile
   rebar3 eunit
   rebar3 lint
   elp eqwalize-all --no-connect --bail-on-error
   ```
   Fix every error/warning the build reports. For front-end changes also run `make web-lint` and `make web-build`.

## Build commands

- `make dev` — `rebar3 shell`; the dashboard server runs on `127.0.0.1:8080`.
- `rebar3 eunit` — run EUnit tests; test fixtures start `gold_store` themselves (in-memory via `{db_path, ":memory:"}`).
- `rebar3 fmt -w` — rewrite `src/`, `test/` with erlfmt (print width 80); `rebar3 fmt -c` only checks. Plain `rebar3 fmt` prints to stdout without writing.
- `rebar3 lint` — Elvis style lint (`elvis.config`; erlfmt owns formatting, so Elvis formatting rules are disabled and it covers naming, complexity, structure, and best practices); `elp eqwalize-all --no-connect --bail-on-error` — eqWAlizer static type analysis via ELP (`erl_opts` include `warnings_as_errors`, so the compiler itself is the first lint gate); `rebar3 xref` — undefined/deprecated call checks.
- `make check` — format check + compile + eunit + lint + eqwalizer + xref in one go.
- `make cover` — eunit plus a coverage report in `_build/test/cover/index.html`.
- `make release` — assemble a self-contained relx release in `_build/default/rel/gold_price`.
- `make web-build` — build the Vite + React front-end into `priv/static/index.html`.
- `make web-dev` — Vite dev server on `:5173` (proxies `/api` to `:8080`).

## Conventions

- Domain data uses OTP 29 native records defined in `gold_types` (experimental language feature): they cannot live in a header, so consumers use `-import_record(gold_types, [...])`, and `gold_types` must be loaded before any external record construction (`gold_price_app:start/2` and test fixtures call `code:ensure_loaded(gold_types)`).
- Scheduled jobs live in `config/sys.config` under `scheduler_jobs` as `{interval_ms, {M, F, A}}` tuples handled by `gold_scheduler`; business actions are plain functions in `gold_jobs`, never self-scheduling GenServers with `erlang:send_after`.
- Errors: return `{error, reason}` tuples instead of raising; log-and-continue in pollers (`logger:warning`), fail fast only in `gold_store:init/1`.
- All background work (cron jobs, WS catch-up, REST fallback) runs through `gold_task_sup:run(M, F, A)` so tasks are supervised and failures are logged by `gold_task`; never `spawn/1` ad hoc.
- The cowboy listener is embedded in `gold_sup` via `ranch:child_spec/5` (never `cowboy:start_clear/3`, which registers under `ranch_sup` and cannot be stopped by our tree).
- Every exported function carries a `-spec`; specs reference `gold_types:quote()/kline()/premium()` rather than raw records. Config `binance_*_host` values are binaries.
- Timestamps are milliseconds since the Unix epoch, stored as SQLite `INTEGER` (Erlang `integer`).
- SQL lives in `gold_store.erl` as named `-define(..._SQL, ...)` macros; prepared statements are created once in `gold_store:init/1` for the hot insert paths (`esqlite3:prepare/bind/fetchall/reset` with positional `?` params), ad-hoc `esqlite3:q/3` for reads. esqlite returns `undefined` for SQL NULL and has no boolean bind — store `closed` as 0/1 and convert at the boundary.
- Batch kline upserts run inside `BEGIN`/`COMMIT` on the single `gold_store` GenServer; all Store callers go through its public API, never raw `gen_server:call`.
- SQLite specifics: `INTEGER PRIMARY KEY AUTOINCREMENT` instead of sequences, `/` integer division, `ROW_NUMBER() OVER (...)` subqueries with `WHERE rn = 1` for bucket thinning, named `WINDOW` with `FIRST_VALUE`/`LAST_VALUE`/`MAX`/`MIN`/`SUM` for kline bucket aggregation; pragmas `journal_mode = WAL`, `synchronous = NORMAL`, `busy_timeout = 5000` set in init.
- Non-ASCII characters in binary literals must use the `/utf8` segment modifier (`<<"伦敦金"/utf8>>`); plain binary string literals truncate codepoints above 255 to their low byte on this toolchain.
- The HTTP API JSON shapes (`/api/quotes`, `/api/klines`, `/api/premium`) are consumed by `web/src` — keep field names (`showName`, `fetchedAt`, `premiumPct`, `t`/`ct`/`o`/`h`/`l`/`c`/`v`/`closed`) exactly in sync, and keep all series sorted chronologically ascending (oldest first) — the frontend takes the last element as the latest value.
- JSON encode/decode uses the OTP built-in `json` module; binary keys in maps.
- The dashboard bundle is read from `priv/static/index.html` on every request in `gold_web`; rebuild the frontend (`make web-build`) when `web/` changes.
- `rebar3 eunit` starts no supervision tree by default; test fixtures start `gold_store` themselves (in-memory via `{db_path, ":memory:"}`) and stop it in cleanup.
