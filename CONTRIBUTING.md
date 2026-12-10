# Contributing to rails-ai-bridge

Thanks for your interest in contributing! This guide covers everything you need to get started.

## Development Setup

```bash
git clone https://github.com/igmarin/rails-ai-bridge.git
cd rails-ai-bridge
bundle install
bundle exec rspec
bundle exec rubocop --parallel
```

The test suite uses [Combustion](https://github.com/pat/combustion) to boot a minimal Rails app in `spec/internal/`. No external database required — tests run against an in-memory SQLite database.

## Project Structure

```
lib/rails_ai_bridge/
├── introspectors/          # Built-in introspectors (schema, models, non_ar_models, routes, …)
├── tools/                  # 22 built-in MCP tools (detail levels, pagination, extensible)
├── rubydex_adapter.rb       # Rubydex API wrapper (singleton + query interface)
├── rubydex_adapter/         # Extracted collaborators (one concern each)
│   ├── serializer.rb        # Hash serialization (declaration_to_hash, definition_to_hash, …)
│   ├── indexer.rb           # Graph building + source file scanning
│   ├── method_counter.rb    # Flat method counting pipeline (no nested conditionals)
│   ├── index_path.rb        # IndexPath: keeps rubydex_index_path inside the project root
│   └── codebase_stats.rb    # CodebaseStats: file/declaration/method/reference counts
├── serializers/            # Per-assistant formatters (claude, codex, cursor, devin, copilot, gemini, JSON)
├── server.rb               # MCP server setup (stdio + HTTP)
├── engine.rb               # Rails Engine for auto-integration
└── configuration.rb        # User-facing config (presets, context_mode, limits)
```

## Adding a New Introspector

1. Create `lib/rails_ai_bridge/introspectors/your_introspector.rb` (auto-loaded by Zeitwerk)
2. Implement `#initialize(app)` and `#call` → returns a Hash (never raises)
3. Register it in `lib/rails_ai_bridge/introspector.rb` (`BUILTIN_INTROSPECTORS`)
4. Add the key to the appropriate preset(s) in `Configuration::PRESETS` (`:standard` for core, `:full` for all)
5. Write specs in `spec/lib/rails_ai_bridge/your_introspector_spec.rb`

## Adding a New MCP Tool

1. Create `lib/rails_ai_bridge/tools/your_tool.rb` inheriting from `BaseTool` (auto-loaded by Zeitwerk)
2. Define `tool_name`, `description`, `input_schema`, and `annotations`
3. Implement `def self.call(...)` returning `text_response(string)`
4. Register in `Server::TOOLS`
5. Write specs in `spec/lib/rails_ai_bridge/tools/your_tool_spec.rb`

## Code Style

- Follow RuboCop with the project's custom limits (see `.rubocop.yml` — plugins performance/rails/rspec; method length, ABC size and class length limits are deliberately more permissive than the omakase defaults); run `bundle exec rubocop`

- Ruby 3.3+ features welcome (pattern matching, etc.)
- Every introspector must return a Hash and never raise — wrap errors in `{ error: msg }`
- MCP tools return `MCP::Tool::Response` objects
- All tools must be prefixed with `rails_` and annotated as read-only

## Running Tests

```bash
 bundle exec parallel_rspec     # Full test suite (excludes :perf examples when PERF is unset) (parallel workers, per-worker dummy apps)
 bundle exec rspec              # Full test suite (excludes :perf examples when PERF is unset) (sequential, uses spec/internal)
COVERAGE=1 bundle exec rspec    # Full suite with the 90% line/branch coverage gate (CI runs this)
bundle exec rspec spec/lib/    # Just lib specs
bundle exec rubocop --parallel # Lint check
```

A plain `bundle exec rspec` does not enforce the coverage gate: it runs only
when `CI` or `COVERAGE` is set (`spec/spec_helper.rb`). Run
`COVERAGE=1 bundle exec rspec` to check it locally; the report is written to
`coverage/index.html`.

Parallel runs give each worker its own copy of the dummy app under `tmp/` (a
`spec/internal` copy is made per worker), so concurrent workers never share
files. The perf job stays sequential (`bundle exec rspec --tag perf`) because
it asserts wall-clock budgets.

## Pull Request Process

1. Fork the repo and create your branch from `main`
2. Add tests for any new functionality
3. Ensure `COVERAGE=1 bundle exec rspec` and `bundle exec rubocop` pass
4. Update CHANGELOG.md under an `## [Unreleased]` section
5. Open a PR with a clear title and description

## Reporting Bugs

Open an issue at https://github.com/igmarin/rails-ai-bridge/issues with:
- Ruby and Rails versions
- Gem version
- Steps to reproduce
- Expected vs actual behavior

## Releasing to RubyGems (maintainers)

Pre-flight checklist:

1. **Name availability** — Confirm `rails-ai-bridge` is available (or owned by you) on [RubyGems](https://rubygems.org/gems/rails-ai-bridge).
2. **Version** — Bump `lib/rails_ai_bridge/version.rb`, `server.json`, and the `rails-ai-bridge (x.y.z)` lines in `Gemfile-mutation.lock` and `examples/demo_app/Gemfile.lock` together. The version must match the Git tag (the release workflow expects `v#{VERSION}`); `spec/lib/rails_ai_bridge/release_consistency_spec.rb` guards `server.json`, the CHANGELOG heading, and the lockfiles.
3. **Changelog** — Add a `## [x.y.z]` section in `CHANGELOG.md` (release notes are extracted from it in CI).
4. **Build locally** — `gem build rails-ai-bridge.gemspec` and smoke-test in a dummy Rails app (`rails generate rails_ai_bridge:install`, `rails ai:bridge`, `rails ai:serve`).
5. **MFA** — RubyGems account must have MFA; `spec.metadata["rubygems_mfa_required"]` is already `"true"`.
6. **Trusted publishing** — Prefer [OIDC trusted publishing](https://guides.rubygems.org/trusted-publishing/) through `.github/workflows/release.yml`, which runs on a `v*` tag and configures OIDC itself with the `RUBYGEMS_OIDC_ROLE` repository variable (`rubygems/release-gem@v1` does not work here). Configure the gem owner on RubyGems to trust this repository/workflow.
7. **Secrets** — Avoid API keys in the repo; rely on trusted publishing or short-lived CI secrets.
8. **MCP registry** — If you publish `server.json` to the MCP registry, coordinate the `name` field (`io.github.igmarin/rails-ai-bridge`) with registry requirements.
9. **Post-release** — Verify `bundle add rails-ai-bridge` from RubyGems and that badges in the README resolve.
