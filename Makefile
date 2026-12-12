.PHONY: deps dev test format format-check lint dialyzer check web-build web-dev web-lint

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

# Style lint (Elvis) and static analysis (Dialyzer)
lint:
	rebar3 lint
	rebar3 dialyzer

dialyzer:
	rebar3 dialyzer

# Full backend check: format, compile, tests, lint, dialyzer
check: format-check
	rebar3 compile
	rebar3 eunit
	rebar3 lint
	rebar3 dialyzer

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
