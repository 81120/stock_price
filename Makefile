.PHONY: web-build build web-dev dev start lint

# Lint (oxlint) and format-check (oxfmt) the front-end.
lint:
	npm --prefix web run lint
	npm --prefix web run format:check

# Build the Vite + React front-end into web/dist/index.html (self-contained).
web-build:
	npm --prefix web run build

# Full production build: front-end bundle, then dune (which embeds it).
build: web-build
	dune build @default

# Vite dev server on :5173 (proxies /api to the OCaml server on :8080).
web-dev:
	npm --prefix web run dev

# Build and run the OCaml dashboard server on http://127.0.0.1:8080.
dev:
	dune build @default
	./_build/default/bin/main.exe
