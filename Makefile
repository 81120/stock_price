.PHONY: deps dev test format format-check lint eqwalizer xref cover check release web-build web-dev web-lint

# Download and build Erlang dependencies
deps:
	rebar3 get-deps
	rebar3 compile

# Run the dashboard server on http://127.0.0.1:8080
dev:
	rebar3 shell

# Run EUnit tests
test:
	rebar3 eunit

# Format Erlang sources in place with erlfmt
format:
	rebar3 fmt -w

# Verify Erlang sources are erlfmt-clean
format-check:
	rebar3 fmt -c

# Style lint (Elvis)
lint:
	rebar3 lint

# Static type analysis (eqWAlizer via ELP)
eqwalizer:
	elp eqwalize-all --no-connect --bail-on-error

# Call-graph checks (undefined/deprecated calls, unused locals)
xref:
	rebar3 xref

# Test coverage report (rebar3 cover after `rebar3 eunit`)
cover:
	rebar3 do eunit, cover

# Build a self-contained release into _build/default/rel/gold_price
release:
	rebar3 release

# Full backend check: format, compile, tests, lint, eqwalizer
check: format-check
	rebar3 compile
	rebar3 eunit
	rebar3 lint
	elp eqwalize-all --no-connect --bail-on-error
	rebar3 xref

# Build the Vite + React front-end into priv/static/index.html (self-contained)
web-build:
	npm --prefix web run build
	cp web/dist/index.html priv/static/index.html

# Vite dev server on :5173 (proxies /api to the server on :8080)
web-dev:
	npm --prefix web run dev

# Lint and format-check the front-end
web-lint:
	npm --prefix web run lint
	npm --prefix web run format:check
