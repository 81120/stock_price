.PHONY: deps dev test web-build web-dev lint format

# Install Elixir dependencies
deps:
	mix deps.get

# Run the dashboard server on http://127.0.0.1:8080
dev:
	mix run --no-halt

# Run ExUnit tests (never starts the application tree)
test:
	mix test --no-start

# Build the Vite + React front-end into priv/static/index.html (self-contained)
web-build:
	npm --prefix web run build
	cp web/dist/index.html priv/static/index.html

# Vite dev server on :5173 (proxies /api to the server on :8080)
web-dev:
	npm --prefix web run dev

# Format Elixir code
format:
	mix format

# Format-check Elixir + lint and format-check the front-end
lint:
	mix format --check-formatted
	npm --prefix web run lint
	npm --prefix web run format:check
