# AGENTS.md

Guidance for working in this OCaml project (`gold_price`).

## Project layout

- `lib/` — the library: `store.ml` (SQLite persistence), `fetch.ml` (upstream quote API), `quote.ml` (quote parsing), `binance.ml` / `binance_ws.ml` (Binance REST/WebSocket), `web.ml` (HTTP dashboard + JSON API), `dashboard.ml` (generated from `web/dist/index.html` — do not edit).
- `bin/` — the `main.ml` entry point.
- `web/` — Vite + React front-end, embedded into the binary at build time.
- Tests live next to the modules they test (`lib/*_test.ml`), as dune inline tests (`let%test_unit` / `let%test_module` with `(inline_tests)` in `lib/dune`).

## Required rules

1. Follow Jane Street's coding style. Use `Core` as the standard library (`open Core`, prefer `List.map ~f`, `Option.value ~default`, `Or_error`, `Int64` helpers, etc.) and Eio's direct-style IO (`Switch.run`, `Eio.Net`, `Eio.Flow` — no lwt/async monadic style).
2. Use Jane Street's ocamlformat profile. Formatting is governed by `.ocamlformat` (`profile = janestreet`, ocamlformat 0.30.0). Run `dune build @fmt` to check/format; never hand-align code against the formatter.
3. Do not write any comments in code. No `(* ... *)` comments, no doc comments, nothing — code must be self-explanatory.
4. Every module must have a corresponding `.mli`. When adding a new `.ml` module, add a `.mli` that declares its public interface (and keep it in sync when the implementation changes). Test-only modules (`*_test.ml`) are exempt.
5. After updating code, make sure all checks pass before finishing:
   ```
   dune build @default        # build (requires web/dist: run `make web-build` first if needed)
   dune build @fmt            # ocamlformat check
   dune test                  # inline tests
   ```
   Fix every error/warning the build reports. For front-end changes also run `make lint` and `make web-build`.

## Build commands

- `make build` — full production build (front-end bundle, then dune).
- `make dev` — build and run the dashboard server on `127.0.0.1:8080`.
- `make web-dev` — Vite dev server on `:5173` (proxies `/api` to `:8080`).
- `dune test` — run inline tests.

## Conventions

- Errors: return `X Or_error.t` instead of raising; wrap SQLite/IO calls in `Or_error.try_with` and tag with `Or_error.tag_arg` for context.
- Timestamps are milliseconds since the Unix epoch, stored as SQLite INTEGER (OCaml `int`).
- SQL lives in `store.ml` as named `..._sql` constants using `{sql|...|sql}` quoting; prepared statements are `prepare` → bind → step → `finalize`.
- Public functions take labeled arguments (`~code`, `~points`) and end with `unit` when the result should not be memoized.
- The database schema is created idempotently in `Store.create` (`CREATE TABLE IF NOT EXISTS`); add new indexes/tables there so existing `gold_price.db` files are migrated on open.
- Front-end: TypeScript in `web/src`, ECharts for charts.
