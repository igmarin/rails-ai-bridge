# rails-ai-bridge guide

Commands, tools, config, and setup. For the short path, use the [README](../README.md).

---

## Table of Contents

- [Installation](#installation)
- [Context Modes](#context-modes)
- [Generated Files](#generated-files)
- [All Commands](#all-commands)
- [Reading confidence tags](#reading-confidence-tags)
- [MCP Tools — Full Reference](#mcp-tools--full-reference)
- [MCP Resources](#mcp-resources)
- [MCP Server Setup](#mcp-server-setup)
- [Configuration — All Options](#configuration--all-options)
- [Introspectors — Full List](#introspectors--full-list)
- [Keeping your own notes in `CLAUDE.md`](#keeping-your-own-notes-in-claudemd)
- [Extending the built-ins](#extending-the-built-ins)
- [Rubydex Integration](#rubydex-integration-semantic-code-analysis)
- [Skill Packs](#skill-packs)
- [AI Assistant Setup](#ai-assistant-setup)
- [Stack Compatibility](#stack-compatibility)
- [Diagnostics](#diagnostics)
- [Watch Mode](#watch-mode)
- [Works Without a Database](#works-without-a-database)
- [Security](#security)
- [Troubleshooting](#troubleshooting)

---

## Installation

### New project

```bash
bundle add rails-ai-bridge
rails generate rails_ai_bridge:install
rails ai:bridge
```

This creates:
1. `config/initializers/rails_ai_bridge.rb` — configuration file
2. `config/rails_ai_bridge/overrides.md` — stub (omit-merge line); `overrides.md.example` — outline (not merged)
3. `.mcp.json` — MCP auto-discovery for MCP-capable clients
4. Assistant-specific context files — including `AGENTS.md` for Codex

### Existing project

```bash
# Add to Gemfile
gem "rails-ai-bridge"

# Install
bundle install
rails generate rails_ai_bridge:install

# Generate bridge files
rails ai:bridge

# Verify everything works
rails ai:doctor
```

### What the install generator does

1. Creates `.mcp.json` in project root (MCP auto-discovery)
2. Creates `config/initializers/rails_ai_bridge.rb` with commented defaults
3. Creates `config/rails_ai_bridge/overrides.md` (stub) and `overrides.md.example` when absent — remove the omit-merge line from `overrides.md` before real rules are merged
4. Adds `.ai-context.json` to `.gitignore` (JSON cache — markdown files should be committed)
5. Generates all bridge files

### Install profiles

The generator prompts you to pick a profile (or pass `--profile` to skip the prompt):

| Profile | What it generates | Split rule dirs |
|---------|-------------------|-----------------|
| `custom` *(default)* | Per-format prompts — pick exactly what you need | Yes |
| `minimal` | AGENTS.md plus Claude, Cursor, Devin, Copilot, Gemini shims | No |
| `full` | Every format | Yes |
| `mcp` | Only `.mcp.json` — generate files later with `rails ai:bridge` | — |

```bash
# Non-interactive — select profile upfront
rails generate rails_ai_bridge:install --profile=minimal

# CI/CD — skip file generation entirely
rails generate rails_ai_bridge:install --skip-context
rails ai:bridge   # generate later
```

Optional: `gem install rails-ai-bridge` installs the gem into your Ruby environment; you still add it to the app’s `Gemfile` for a Rails project.

### Verify the integration in *your* Rails app

1. **`bundle install` must finish cleanly** — until it does, `bundle exec rails -T` and `rails ai:serve` (from `.mcp.json`) cannot be verified. Merging this gem to `main` does not fix a broken or incomplete bundle on the host app.
2. **Regenerate in one shot** — run `rails ai:bridge` (not only a single format) so route/controller summaries and relevance ordering stay consistent across `CLAUDE.md`, `.cursor/rules/`, and `.github/instructions/`.
3. **Keep team-specific rules** — generated files are snapshots. Use **`config/rails_ai_bridge/overrides.md`** for org-specific constraints (merged only after you **delete the first-line** `<!-- rails-ai-bridge:omit-merge -->` stub). Until then, the gem does not inject placeholder text into Copilot/Codex. See **`overrides.md.example`** for an outline. Alternatively re-merge into generated files after each `rails ai:bridge` (see `.codex/README.md`).
4. **Tune list sizes** — `RailsAiBridge.configure { |c| c.copilot_compact_model_list_limit = 5 }` (and `codex_compact_model_list_limit`); set `0` to list no model names and point only to MCP.
5. **Check your readiness** — `rails ai:doctor` prints a 0–100 score and flags anything missing after first install.

---

## Context Modes

The gem has two context modes that control how much data goes into the generated files:

### Compact mode (default)

```bash
rails ai:bridge
```

- CLAUDE.md ≤150 lines
- copilot-instructions.md ≤500 lines
- Files contain a project overview + MCP tool reference
- AI uses MCP tools for detailed data on-demand
- **Best for:** all apps, especially large ones (30+ models)

### Full mode

```bash
rails ai:bridge:full
# or
CONTEXT_MODE=full rails ai:bridge
```

- Dumps everything into context files (schema, all models, all routes, etc.)
- Can produce thousands of lines for large apps
- **Best for:** small apps (<30 models) where the full dump fits in context

### Per-format with mode override

```bash
# Full dump for Claude only, compact for everything else
CONTEXT_MODE=full rails ai:bridge:claude

# Full dump for Cursor only
CONTEXT_MODE=full rails ai:bridge:cursor

# Full dump for Devin only (still respects 6K char limit)
CONTEXT_MODE=full rails ai:bridge:devin

# Full dump for Copilot only
CONTEXT_MODE=full rails ai:bridge:copilot
```

### Set mode in configuration

```ruby
# config/initializers/rails_ai_bridge.rb
RailsAiBridge.configure do |config|
  config.context_mode = :full  # or :compact (default)
end
```

---

## Generated Files

`rails ai:bridge` generates **19+ files** across all AI assistants (counts include Codex and split rules).

### Claude Code (5 files)

| File | Purpose | Notes |
|------|---------|-------|
| `CLAUDE.md` | Main context file | ≤150 lines in compact mode. Claude Code reads this automatically. |
| `.claude/rules/rails-context.md` | Semantic layer | App metadata + models grouped by `semantic_tier`, ordered by task relevance, plus bounded endpoint focus. In **compact** mode, at most 20 names per tier with an overflow line pointing to `rails_get_model_details`; **full** mode lists all. |
| `.claude/rules/rails-schema.md` | Database table listing | Auto-loaded by Claude Code alongside CLAUDE.md. Adds coarse table-size buckets when `database_stats` is enabled. |
| `.claude/rules/rails-models.md` | Model listing with associations | Includes `tier: …` per ActiveRecord model; adds **Non-ActiveRecord classes (POJO/Service)** for plain Ruby classes under `app/models`. |
| `.claude/rules/rails-mcp-tools.md` | Full MCP tool reference | Parameters, detail levels, pagination, workflow guide. |

### Cursor (5 files)

| File | Purpose | Notes |
|------|---------|-------|
| `.cursor/rules/rails-engineering.mdc` | Engineering essentials | `alwaysApply: true` — strong params, auth, N+1, security; points to overrides + full docs. |
| `.cursor/rules/rails-project.mdc` | Project overview | `alwaysApply: true` — stack counts, endpoint focus, gems (capped), `routes_stack_line`. |
| `.cursor/rules/rails-models.mdc` | Model reference | `globs: app/models/**/*.rb` — auto-attaches when editing models; rows are ordered by task relevance. |
| `.cursor/rules/rails-controllers.mdc` | Controller reference | `globs: app/controllers/**/*.rb` — auto-attaches when editing controllers. |
| `.cursor/rules/rails-mcp-tools.mdc` | MCP tool reference | `alwaysApply: true` — always available. |

### Devin (2 files, deprecated)

| File | Purpose | Notes |
|------|---------|-------|
| `.devin/rules/rails-context.md` | Project overview | New Devin rules format. |
| `.devin/rules/rails-mcp-tools.md` | MCP tool reference | Compact — respects 6K per-file limit. |

The `:devin` format is deprecated and will be removed in 6.0 (asking for it by name — `rails ai:bridge:devin`, `generate_context(format: :devin)`, `:devin` in `watcher_formats` — warns). Devin also reads `AGENTS.md`, which the `:codex` format writes.

### Deprecated files

`.cursorrules`, `.devinrules`, and `.codex/README.md` are no longer written by default. Cursor reads
`.cursor/rules/` and `AGENTS.md`, Devin reads `AGENTS.md` and `.devin/rules/` (it does not read
`.devinrules`), and Codex reads only `AGENTS.md`. Copies you already have stay in place; delete them when
you are ready. Set `config.output.legacy_agent_files = true` to keep writing them until 6.0, which removes
the option. The first run with the option on prints a deprecation notice.

### GitHub Copilot (4 files)

| File | Purpose | Notes |
|------|---------|-------|
| `.github/copilot-instructions.md` | Repo-wide instructions | ≤500 lines in compact mode. Order: engineering rules → stack → optional `overrides.md` → performance + Rails patterns → short model list → MCP. |
| `.github/instructions/rails-models.instructions.md` | Model context | `applyTo: app/models/**/*.rb` — loaded when editing models. |
| `.github/instructions/rails-controllers.instructions.md` | Controller context | `applyTo: app/controllers/**/*.rb` — loaded when editing controllers. |
| `.github/instructions/rails-mcp-tools.instructions.md` | MCP tool reference | `applyTo: **/*` — loaded everywhere. |

### Generic (1 file)

| File | Purpose | Notes |
|------|---------|-------|
| `.ai-context.json` | Full structured JSON | For programmatic access or custom tooling. Added to `.gitignore`. |

### Which files to commit

Commit **all files except `.ai-context.json`** (which is gitignored). This gives your entire team AI-assisted context automatically.

### Repo-specific guidance (`config/rails_ai_bridge/overrides.md`)

Optional markdown **merged verbatim** into compact `.github/copilot-instructions.md` and `AGENTS.md` under **Repo-specific guidance** when you run `rails ai:bridge` — **only after** you remove the install stub’s first line: `<!-- rails-ai-bridge:omit-merge -->`. While that line is the first non-empty line in the file, the gem treats overrides as inactive (no placeholder noise in generated files).

- Use **`overrides.md.example`** as a starting outline (that file is never merged).
- Override path: `config.assistant_overrides_path` (relative to `Rails.root` or absolute).
- Cursor does not embed the full file in MDC (size limits); `rails-engineering.mdc` adds a pointer only when mergeable override content exists (stub removed).

The same engineering baseline intentionally appears in Copilot, Codex, and Cursor rules so each client gets local context; change wording once in `SharedAssistantGuidance` in the gem if you maintain a fork.

### Anti-hallucination rules

Every generated file opens with a `## Anti-hallucination rules` section (right after the
freshness header / document intro) telling the assistant to verify before it writes:
query the `rails_*` MCP tools for columns, associations, and routes; mark guesses with
`[ASSUMPTION]`; re-query after writes. The same rules are also embedded in
`.ai-context.json` as an `anti_hallucination_rules` array key. The wording lives in
`RailsAiBridge::Serializers::AntiHallucinationRules` — a single source of truth.

The block is injected into all markdown outputs (main context files **and** the
split-rules files under `.claude/rules/`, `.cursor/rules/`, `.devin/rules/`,
`.github/instructions/`) near the top, so it survives compact-mode bottom-trimming and
Devin's 5,800-character cap, and it is always inside the managed region when
`config.output.managed_region` is enabled.

Disable with `config.output.anti_hallucination_rules = false` (default: `true`).

---

## All Commands

### Context generation

| Command | Mode | Format | Description |
|---------|------|--------|-------------|
| `rails ai:bridge` | compact | all | Generate all bridge files |
| `rails ai:bridge:full` | full | all | Generate all files in full mode |
| `rails ai:bridge:claude` | compact | Claude | CLAUDE.md + .claude/rules/ |
| `rails ai:bridge:codex` | compact | Codex | AGENTS.md |
| `rails ai:bridge:cursor` | compact | Cursor | .cursor/rules/ |
| `rails ai:bridge:devin` | compact | Devin | .devin/rules/ (deprecated, removed in 6.0) |
| `rails ai:bridge:copilot` | compact | Copilot | copilot-instructions.md + .github/instructions/ |
| `rails ai:bridge:gemini` | compact | Gemini | GEMINI.md |
| `rails ai:bridge:json` | — | JSON | .ai-context.json |
| `CONTEXT_MODE=full rails ai:bridge:claude` | full | Claude | Full dump for Claude only |
| `CONTEXT_MODE=full rails ai:bridge:cursor` | full | Cursor | Full dump for Cursor only |
| `CONTEXT_MODE=full rails ai:bridge:devin` | full | Devin | Full dump for Devin only |
| `CONTEXT_MODE=full rails ai:bridge:copilot` | full | Copilot | Full dump for Copilot only |
| `CONFIRM=1 rails ai:bridge` | compact | all | Prompt before overwriting any changed file |

### MCP server

| Command | Transport | Description |
|---------|-----------|-------------|
| `rails ai:serve` | stdio | Start MCP server for stdio clients. Claude Code auto-discovers it via `.mcp.json`; other clients via `--mcp-clients`. |
| `rails ai:serve_http` | Streamable HTTP | Start MCP server at `http://127.0.0.1:6029/mcp`. For remote clients. |

### Utilities

| Command | Description |
|---------|-------------|
| `rails ai:doctor` | Run 21 diagnostic checks. Reports pass/warn/fail with fix suggestions. AI readiness score (0-100). |
| `rails ai:bridge:check` | Regenerate into a temp dir and compare with the committed context files (timestamps ignored). Exits 1 and lists stale or missing paths; writes nothing. A file is missing only if its format has a file on disk (split rules: if one of that format's rule files is on disk), so formats you never installed are skipped. Honors `CONTEXT_MODE` and `MERGE`. For CI and pre-commit hooks. |
| `rails ai:bridge:refresh` | Regenerate only the formats `ai:bridge:check` sees as installed. |
| `rails ai:check` | Run the same checks as `ai:doctor` and exit 1 if any check fails (warnings do not fail). For CI. |
| `rails 'ai:query[section]'` | Print one section of app context from the shell, without MCP. `FORMAT=json\|text`, `DETAIL=summary\|standard\|full`, filters such as `TABLE=`, `MODEL=`, `CONTROLLER=`. `STATIC=1` skips the boot (schema, gems, conventions, tests only). Quote the brackets in zsh. |
| `rails ai:watch` | Watch for file changes and auto-regenerate context files. Requires `listen` gem. |
| `rails ai:inspect` | Print introspection summary to stdout. Useful for debugging. |

### Skill packs

| Command | Description |
|---------|-------------|
| `rails ai:skills:list` | Print the skill catalog from loaded packs. `FORMAT=json` or `rails "ai:skills:list[json]"` for JSON. |
| `rails "ai:skills:resolve[pack,name]"` | Resolve and print a skill's full content. |
| `rails ai:skills:clear_cache` | Remove the local skill pack git cache. |
| `rails ai:registry:validate` | Validate the registry manifest structure. For CI or pre-commit. |
| `rails ai:registry:lockfile` | Write or update the lockfile (`config/rails_ai_bridge/registry.lock`). |

### Bracket syntax

```bash
rails 'ai:bridge_for[claude]'    # Requires quoting in zsh
rails ai:bridge:claude           # Use this instead (no quoting needed)
```

### Overwrite confirmation

By default `rails ai:bridge` silently overwrites files whose content has changed. Set `CONFIRM=1` to be prompted before each overwrite:

```bash
CONFIRM=1 rails ai:bridge          # ask before overwriting any changed file
rails ai:bridge                    # silent overwrite (default)
```

Accepted values for `CONFIRM`: `1`, `true`, `yes`, `y`. Any other value (including `CONFIRM=0`, `CONFIRM=false`) keeps the silent default.

You can also control this behaviour programmatically via `RailsAiBridge.generate_context`:

```ruby
RailsAiBridge.generate_context(on_conflict: :skip)    # never overwrite — keep existing
RailsAiBridge.generate_context(on_conflict: :prompt)  # always ask
RailsAiBridge.generate_context(on_conflict: :overwrite) # default — silent replace

# Custom resolver: proc receives the filepath and returns true to allow overwrite
RailsAiBridge.generate_context(
  on_conflict: ->(path) { path.end_with?('CLAUDE.md') }
)
```

| Value | Behaviour |
|-------|-----------|
| `:overwrite` (default) | Silently replaces changed files |
| `:skip` | Keeps existing files even when content differs |
| `:prompt` | Asks interactively before overwriting (requires an interactive TTY) |
| `Proc` / callable | Invoked with the file path; truthy return = overwrite |

### Watch mode — limiting formats

`rails ai:watch` regenerates all formats by default. Restrict to just the formats you actively use to reduce disk writes during active development:

```ruby
# config/initializers/rails_ai_bridge.rb
RailsAiBridge.configure do |config|
  # Regenerates CLAUDE.md + .claude/rules/* and .cursor/rules/*
  # (split-rule directories are also churned when split_rules: true, the default)
  config.watcher_formats = %i[claude cursor]
end
```

---

## Reading confidence tags

Some tools label each fact with the evidence behind it.

| Tag | Meaning | Sources |
|-----|---------|---------|
| `[VERIFIED]` | Provable at runtime or from the AST | `reflection`, `prism` (controller strong params, with `prism_enabled`), `live`. `rubydex` is recognized by the tag layer, but no tool emits it. |
| `[INFERRED]` | Comes from a pattern or heuristic | `regex`, `heuristic`, schema file parses (the internal `static` source, not the `[STATIC]` tag), and any other source |
| `[STATIC]` | Reserved for a future static tier. Not emitted yet. | none |

Tags appear in two forms:

- **Inline tags** on a single line, such as ``- `name` [INFERRED]`` for a strong param found by regex.
- **A footer** that counts facts by source, such as `Verification: [VERIFIED] reflection (3) · [INFERRED] regex (2)`. Single-controller output (a request for one controller) gets one under the controller heading at every `detail` level. The controller section of full-detail `rails_get_context` output gets one too. Full-detail output gets one per controller in `rails_get_controllers`, and one at the end of `rails_get_view`. Summary and standard lists have no footer.

Tagged output: single-controller output at any `detail` level, full-detail `rails_get_controllers` output, the controller section of full-detail `rails_get_context` output, and full-detail `rails_get_view` output. The schema and model tools also tag facts. Controller and view list output at summary and standard detail has no tags or footers. Other tools don't tag facts yet.

To remove the controller and view tags, set `config.confidence_tags_enabled = false` in the `RailsAiBridge.configure` block. Schema and model tags stay on regardless, because they predate the setting.

`prism_enabled` turns on the Prism pass. It confirms controller strong params that Prism finds as methods in the controller source, and those render as `[VERIFIED]`. `prism_max_files` caps how many files the pass reads per run. Without Prism available, strong params stay `[INFERRED]`.

## MCP Tools — Full Reference

All **22 built-in tools** are **read-only** and **idempotent** — they never modify your application or database. Hosts can append more via `config.additional_tools`.

### rails_get_schema

Returns database schema: tables, columns, indexes, foreign keys.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `table` | string | Specific table name for full detail. Omit for listing. |
| `detail` | string | `summary` (default) / `standard` / `full` |
| `limit` | integer | Max tables to return. Default: 50 (summary), 15 (standard), 5 (full). |
| `offset` | integer | Skip tables for pagination. Default: 0. |
| `format` | string | `markdown` (default) / `json`. `json` returns JSON (also as MCP `structuredContent`) only when `table` is set or `detail` is `full`; a `summary` or `standard` listing stays Markdown. |

**Examples:**

```
rails_get_schema()
  → Summary: table names with column counts (up to 50)

rails_get_schema(detail: "standard")
  → First 15 tables with column names and types

rails_get_schema(table: "users")
  → Full detail for users table: columns, types, nullable, defaults, indexes, FKs

rails_get_schema(detail: "summary", limit: 20, offset: 40)
  → Tables 41-60 with column counts

rails_get_schema(detail: "full", format: "json")
  → Full schema as JSON (all tables)
```

### rails_get_model_details

Returns model details: associations, validations, scopes, enums, callbacks, concerns.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `model` | string | Model class name (e.g. `User`). Case-insensitive. Omit for listing. |
| `detail` | string | `summary` (default) / `standard` / `full`. Ignored when model is specified. |
| `format` | string | `markdown` (default) / `json`. `json` also returns the payload as MCP `structuredContent`. |

**Examples:**

```
rails_get_model_details()
  → Summary: model names, one per line

rails_get_model_details(detail: "standard")
  → All model names with association and validation counts

rails_get_model_details(model: "User")
  → Full detail: table, associations, validations, enums, scopes, callbacks, concerns, methods

rails_get_model_details(model: "user")
  → Same as above (case-insensitive)

rails_get_model_details(detail: "full")
  → All models with full association lists
```

### rails_get_routes

Returns all routes: HTTP verbs, paths, controller actions, route names.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `controller` | string | Filter by controller name (e.g. `users`, `api/v1/posts`). Case-insensitive. |
| `detail` | string | `summary` / `standard` (default) / `full` |
| `limit` | integer | Max routes to return. Default: 100 (standard), 200 (full). |
| `offset` | integer | Skip routes for pagination. Default: 0. |
| `format` | string | `markdown` (default) / `json`. `json` also returns the payload as MCP `structuredContent`. |

**Examples:**

```
rails_get_routes()
  → Standard: routes grouped by controller with verb, path, action

rails_get_routes(detail: "summary")
  → Route counts per controller with verb breakdown

rails_get_routes(controller: "users")
  → All routes for UsersController

rails_get_routes(controller: "api")
  → All routes matching "api" (partial match, case-insensitive)

rails_get_routes(detail: "full", limit: 50)
  → Full table with route names, first 50 routes

rails_get_routes(detail: "standard", limit: 20, offset: 100)
  → Routes 101-120
```

### rails_get_controllers

Returns controller details: actions, inherited filters, strong params, concerns.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `controller` | string | Specific controller name (e.g. `UsersController`). Case-insensitive. |
| `detail` | string | `summary` / `standard` (default) / `full`. Ignored when controller is specified. |

**Examples:**

```
rails_get_controllers()
  → Standard: controller names with action lists

rails_get_controllers(detail: "summary")
  → Controller names with action counts

rails_get_controllers(controller: "UsersController")
  → Full detail: parent class, actions, inherited filters (with only/except and source class), strong params

rails_get_controllers(detail: "full")
  → All controllers with actions, filters, and strong params
```

### rails_get_config

Returns application configuration.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `format` | string | `markdown` (default) / `json`. `json` also returns the payload as MCP `structuredContent`. |

**Returns:** cache store, session store, timezone, middleware stack, initializers, credentials keys, current attributes.

#### Timezone facts

The raw `:config` payload includes `timezone` (the configured `config.time_zone`)
and `timezone_confirmed`. Confirmation is `true` when the current thread's
`Time.zone` and the configured zone resolve to the same IANA identifier. Rails
names such as `Eastern Time (US & Canada)` and IANA names such as
`America/New_York` are both supported.

Confirmation is `false` when the runtime zone is unavailable or different, for
example inside `Time.use_zone` with another zone. It describes the introspecting
thread at the time of the read, not every request's timezone. `rails_get_config`
and the config section of `:full` context files add a `Timezone confirmed` line
("yes, Time.zone matches config.time_zone at runtime" or "no, configured value
only") when the flag is present. Compact context files and `rails_get_context`
do not render it, and no confidence tag is attached. Config introspection
requires boot; static mode reports it as skipped and does not infer timezone
settings from `db/schema.rb`.

```
rails_get_config()
  → Cache: redis_cache_store, Session: cookie_store, TZ: UTC, ...
```

### rails_get_test_info

Returns test infrastructure details. No parameters.

**Returns:** test framework (rspec/minitest), factories/fixtures with locations and counts, system tests, CI config, coverage tool, test helpers.

```
rails_get_test_info()
  → Framework: rspec, Factories: spec/factories (12 files), CI: .github/workflows/ci.yml, ...
```

### rails_get_gems

Returns notable gems categorized by function.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `category` | string | `auth` / `jobs` / `frontend` / `api` / `database` / `files` / `testing` / `deploy` / `all` (default) |

**Returns:** 70+ recognized gems grouped by category (auth, jobs, admin, monitoring, search, pagination, etc.) with versions and descriptions. The `category` filter covers the categories listed in the table above.

```
rails_get_gems()
  → auth: devise (4.9.3), jobs: sidekiq (7.2.1), ...

rails_get_gems(category: "auth")
  → Only the auth gems
```

### rails_get_conventions

Returns detected architecture patterns. No parameters.

**Returns:** architecture patterns (MVC, service objects, STI, etc.), directory structure with file counts, config files, detected patterns.

```
rails_get_conventions()
  → Architecture: [MVC, Service objects, Concerns], Patterns: [STI, Polymorphism], ...
```

### rails_search_code

Ripgrep-powered regex search across the codebase (Ruby fallback if `rg` is unavailable).

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `pattern` | string | **Required.** Regex pattern to search for. Size capped by `config.search_code_pattern_max_bytes` (default 2048). |
| `path` | string | Optional subdirectory under `Rails.root` (e.g. `app/models`). Default: entire app. |
| `file_type` | string | Filter by file type (e.g. `rb`, `erb`, `js`). Alphanumeric only. Extra types: `config.search_code_allowed_file_types`. |
| `max_results` | integer | Max results to return. Default: **30**, max: 100. |

**Examples:**

```
rails_search_code(pattern: "has_secure_password")
  → All files containing has_secure_password

rails_search_code(pattern: "class.*Controller", file_type: "rb")
  → All Ruby files with controller class definitions

rails_search_code(pattern: "def create", path: "app/controllers", file_type: "rb", max_results: 50)
  → First 50 matches under app/controllers
```

**Security:** Uses `Open3.capture2` with array arguments (no shell injection). Validates `file_type`. Blocks path traversal. Both backends skip symlinked files and reject directory aliases into `excluded_paths`. The Ruby fallback streams lines and stops when the result cap is reached. Optional wall-clock limit per call: `config.search_code_timeout_seconds` (default 5; set `0` to disable).

### rails_search_semantic

Semantic code search using rubydex. Searches declarations (classes, modules, methods, constants) by name and returns structured results with types, locations, and relationships. Requires `config.rubydex_enabled = true` (default).

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `query` | string | **Required.** Search query for declarations (e.g. `User`, `Foo::Bar`, `User#save`). |
| `path` | string | Optional file path filter (relative to Rails root). |
| `max_results` | integer | Maximum results. Default: 20, max: 50. |

**Examples:**

```
rails_search_semantic(query: "User")
  → All declarations matching "User" with types and locations

rails_search_semantic(query: "ApplicationController", path: "app/controllers")
  → Declarations matching "ApplicationController" in app/controllers

rails_search_semantic(query: "Service", max_results: 30)
  → Up to 30 service-like declarations
```

**Notable:** Results include ancestors, descendants, and inline definitions when available, making this a richer alternative to `rails_search_code` for understanding code structure and relationships.

### rails_query

Runs a single read-only SELECT statement on the app's established ActiveRecord connection and returns compact JSON.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `sql` | string | **Required.** A single plain SELECT statement; one trailing semicolon is allowed. Multiple statements, CTEs (`WITH`), and mutating/locking clauses are rejected. |
| `row_limit` | integer | Max rows (hard cap 100). Defaults: 20 (standard), 100 (summary/full). |
| `detail` | string | `summary` (columns + bounded row count + truncation flag), `standard` (default), `full`. |

**Opt-in:** registered only when `config.enable_data_tools = true` (default `false`).

**Security:** SELECT-only allowlist (CTEs rejected in v1 — mutating CTEs allow writes inside `WITH`); `FOR UPDATE`/`FOR SHARE`/`LOCK IN SHARE MODE` and `SELECT ... INTO` (including `INTO OUTFILE`) rejected. On PostgreSQL the statement runs inside a `READ ONLY` transaction with `statement_timeout`; on other adapters the keyword guard is best-effort. Hard 100-row cap, 5s statement timeout. Credential-like columns (`password`, `token`, `secret`, `api_key`, `auth`, `password_digest`, `secret_access_key`, …) are replaced with `[redacted]` — best-effort: column aliases can bypass the match. Runs on the app's existing connection, so introspection exclusions (`excluded_models`/`excluded_tables`) do not restrict it.

The row cap is enforced in SQL before ActiveRecord materializes the result, fetching
at most `row_limit + 1` rows (maximum 101) to detect truncation. Existing SQL
`LIMIT`/`OFFSET` clauses are preserved. Use unique column aliases for portable
queries, because the SELECT runs as a derived table. `row_count` is the bounded count, not the
query's unrestricted total: it is exact when `truncated` is `false`; when `true`,
more rows matched than the reported count. Summary uses the same bound and
includes `truncated`, but omits `rows`. The cap bounds result materialization;
sorting, aggregation, and other database work remain subject to the timeout.

### rails_read_logs

Returns a redacted tail of a log file under the app's `log/` directory as compact JSON.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `file` | string | **Required.** Log file name relative to `log/` (e.g. `production.log`, `nested/app.log`). |
| `lines` | integer | Tail length (hard cap 400). Defaults: 50 (standard), 400 (full). |
| `detail` | string | `summary` (metadata only), `standard` (default), `full`. |

**Opt-in:** registered only when `config.enable_data_tools = true` (default `false`).

**Security:** Only files under `Rails.root/log` resolve (expanded-path prefix check — `../`, absolute paths, and dot-segment tricks are rejected). Per-line byte cap. Every line is redacted via `MessageSanitizer`.

### rails_explain_symbol

Explains a Ruby/Rails symbol from a **local code intelligence index**. Runs the matching CLI in-process with a timeout. Never contacts a network service.

**Index selection (fallback order):**

1. `.codegraph/` exists under `Rails.root` → runs `codegraph explore --path <root> -- <query>` (richer source + call paths).
2. Otherwise `graphify-out/graph.json` exists → runs `graphify query "<query>" --graph graphify-out/graph.json --budget 2000`.
3. Neither exists → returns setup instructions (`codegraph init` / `codegraph index`, or `graphify extract .`).

A CLI failure (missing binary, timeout, non-zero exit) also degrades to the setup message instead of raising.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `query` | string | Symbol or natural-language question (e.g. `User`, `User#save`). Preferred when both are sent. |
| `symbol` | string | Alias for `query`. |

### Code intelligence indexes

The `:code_intelligence` introspector (in the `:full` preset, or add `config.introspectors << :code_intelligence`) reports the local index state in the `## Code Intelligence Indexes` context section and via `rails_get_context`:

| Field | Meaning |
|-------|---------|
| `codegraph.present` / `index_path` / `indexed_at` | Whether `.codegraph/codegraph.db` exists and when it was last modified |
| `graphify.present` / `graph_path` / `generated_at` | Whether `graphify-out/graph.json` exists and when it was last modified |
| `graphify.graph_commit` | Commit SHA parsed from `graphify-out/GRAPH_REPORT.md` ("Built from commit: ...") |
| `graphify.head_commit` | Current `git rev-parse HEAD` (nil outside a git repo) |
| `graphify.stale` | `true` when the graph predates HEAD, `false` when current, `nil` when either commit is unknown |

Stale or missing indexes do not break anything: `rails_explain_symbol` falls back to the setup message, and the context section simply reports what the assistant can (and cannot) rely on.

### Rubydex configuration reference

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `rubydex_enabled` | Boolean | `true` | Enable rubydex integration |
| `rubydex_index_path` | String | `"tmp/rubydex_index"` | Index storage path (must stay within `Rails.root`; path-traversal attempts are silently rejected and the default is used) |
| `semantic_introspector_enabled` | Boolean | `false` | **Deprecated, no effect; removed in 6.0.** Setting it warns through `RailsAiBridge.deprecator`. Add `:semantic` to `config.introspectors` instead. |
| `semantic_context_depth` | Symbol | `:standard` | **Deprecated, no effect; removed in 6.0.** Setting it warns through `RailsAiBridge.deprecator`. |
| `rubydex_incremental_threshold` | Float | `0.3` | Fraction of changed files (0.0–1.0) above which `IncrementalIndexer` performs a full rebuild instead of patching the existing graph |
| `rubydex_persist_index` | Boolean | `false` | Write the mtime snapshot to disk so incremental re-indexing survives process restarts |

**Incremental indexing:** `IncrementalIndexer` records file mtimes as integer seconds to avoid floating-point drift. On each subsequent call it diffs the current mtime map against the snapshot and only re-parses changed files. When `rubydex_persist_index` is `true`, the snapshot is saved alongside the index so the benefit extends across process restarts. A full rebuild is triggered automatically when the fraction of changed files exceeds `rubydex_incremental_threshold`.

### rails_get_view

View-layer context: layouts, templates, partials, helpers, components. Requires the `:views` introspector (included in the `:full` preset, or add `config.introspectors << :views`).

**Parameters:** optional `path` (file under the configured logical `app/views` path), `controller`, `partial`, and `detail` (`summary` / `standard` / `full`).

### rails_get_stimulus

Stimulus controller metadata: targets, values, actions, outlets, classes. Requires the `:stimulus` introspector (included in `:full`, or add `config.introspectors << :stimulus`).

**Parameters:** optional `controller` name and `detail` (`summary` / `standard` / `full`).

### rails_get_context

Context for one model, controller, or feature in a single call: table, model, matching routes, controller actions and filters, and related tests. It reads local introspector snapshots only and makes no outbound calls. Give at least one of `model`, `controller`, or `feature`.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `model` | string | ActiveRecord model class name (e.g. `User`). |
| `controller` | string | Controller name (e.g. `PostsController` or `posts`). |
| `feature` | string | Loose feature name used to find a related model and controller when those are omitted (e.g. `posts`). |
| `detail` | string | `summary` (default) / `standard` / `full` |

### rails_list_registry

Lists the skill pack registry catalog. Requires `config/rails_ai_bridge/registry.json`; see [Skill Packs](#skill-packs).

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `type` | string | **Required.** `skills` / `agents` / `packs` |
| `pack` | string | Limit skills or agents to one pack (e.g. `rails`). Ignored when `type` is `packs`. |

### rails_resolve_skill

Returns the full content of a named skill or agent from the registry. Follows pack priority and deprecation redirects.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `name` | string | **Required.** Skill or agent name (e.g. `code-review`). |
| `pack` | string | Prefer this pack. If it doesn't have the skill, the highest-priority match from another loaded pack is returned with a pack-mismatch notice. Default: the highest-priority match across loaded packs. |
| `type` | string | `skill` (default) / `agent` |

### rails_use_skill

Loads a named skill so the assistant applies it to the current task. Use `rails_resolve_skill` to read a skill without applying it.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `name` | string | **Required.** Skill name (e.g. `code-review`). |

### rails_use_agent

Loads a named agent or workflow so the assistant follows it for the current task. Use `rails_resolve_skill` with `type: "agent"` to read it without adopting it.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `name` | string | **Required.** Agent or workflow name (e.g. `tdd-workflow`). |

### rails_list_context_providers

Lists the context providers declared in the registry manifest, with type, endpoint, optional flag, and requested tool specs. No parameters.

### rails_get_provider_context

Fetches context from external MCP providers declared in the registry manifest. Requires `context_providers.enabled = true` and the provider host in `context_providers.allowed_hosts`; see [mcp-security.md](mcp-security.md). Separate from `rails_get_context`, which stays local.

**Parameters:**

| Param | Type | Description |
|-------|------|-------------|
| `provider` | string | Provider name from the registry manifest. Omit to fetch declared providers in order until `max_providers` (default 8) or `aggregation_budget_seconds` (default 30) is reached. Name a provider to fetch one the default batch didn't reach. |

### Detail Level Summary

| Level | What it returns | Default limit | Best for |
|-------|----------------|---------------|----------|
| `summary` | Names + counts | 50 | Getting the landscape, understanding what exists |
| `standard` | Names + key details | 15 | Working context, column types, action names |
| `full` | Everything | 5 | Deep inspection, indexes, FKs, constraints |

### Recommended Workflow

1. **Start with `detail:"summary"`** to see what exists
2. **Filter by name** (`table:`, `model:`, `controller:`) for the item you need
3. **Use `detail:"full"`** only when you need indexes, foreign keys, or constraints
4. **Paginate** with `limit` and `offset` for large result sets

---

## MCP Resources

In addition to tools, the gem registers static MCP resources that AI clients can read directly:

| Resource URI | Description |
|-------------|-------------|
| `rails://bridge/meta` | Gem version and enabled feature flags (JSON) |
| `rails://schema` | Full database schema (JSON) |
| `rails://routes` | All routes (JSON) |
| `rails://conventions` | Detected patterns and architecture (JSON) |
| `rails://gems` | Notable gems with categories (JSON) |
| `rails://controllers` | All controllers with actions and filters (JSON) |
| `rails://config` | Application configuration (JSON) |
| `rails://tests` | Test infrastructure details (JSON) |
| `rails://migrations` | Migration history and statistics (JSON) |
| `rails://engines` | Mounted engines with paths and descriptions (JSON) |
| `rails://views` | View-layer summary (JSON); template `rails://views/{path}` resolves through the configured logical `app/views` path |
| `rails://stimulus` | Stimulus summary (JSON); template `rails://stimulus/{name}` |
| `rails://models/{name}` | Per-model details (resource template) |

---

## MCP Server Setup

### 1. HTTP Server (Highly Recommended for IDEs)

If you use a Ruby version manager like `rbenv` or `rvm`, IDEs (like **Antigravity**, **Cursor**, or **Devin**) often fail to load the correct Ruby environment when launching sub-processes. The most bulletproof approach is to mount the MCP server directly into your running Rails application over HTTP. The endpoint speaks MCP Streamable HTTP (the `mcp` gem's `StreamableHTTPTransport`), not the legacy SSE transport.

1. Enable the HTTP server in your initializer (`config/initializers/rails_ai_bridge.rb`):

```ruby
RailsAiBridge.configure do |config|
  config.auto_mount = true
  config.http_path  = "/mcp"       # The endpoint the IDE will connect to
  config.http_bind  = "127.0.0.1"  # Localhost only for security
end
```

2. Start your Rails server normally in your terminal:
```bash
bin/rails server
```

3. In your IDE's MCP settings (e.g., Antigravity, Cursor), add a new MCP server:
- **Type**: Streamable HTTP (`"type": "http"` in Claude Code and VS Code, `httpUrl` in Gemini CLI, `url` in Codex). Do not pick `SSE`: this endpoint does not speak the legacy SSE transport.
- **Name**: `rails-ai-bridge`
- **URL**: `http://localhost:3000/mcp` (Adjust port if your Rails server runs on a different port)

### 2. Standard STDIO Server (For Claude Code & CLI Tools)

For CLI tools like **Claude Code**, the standard stdio sub-process works perfectly because it inherits your active terminal's shell environment.

The install generator creates `.mcp.json` in your project root with this configuration:

```json
{
  "mcpServers": {
    "rails-ai-bridge": {
      "type": "stdio",
      "command": "bundle",
      "args": ["exec", "rails", "ai:serve"]
    }
  }
}
```

**Claude Code** auto-detects this file automatically. 

If you absolutely must use STDIO in an IDE that struggles with `rbenv`/`nvm`, explicitly passing the Gemfile or using a wrapper script is required:

```json
{
  "mcpServers": {
    "rails-ai-bridge": {
      "command": "bundle",
      "args": ["exec", "rails", "ai:serve"],
      "env": {
        "BUNDLE_GEMFILE": "${workspaceFolder}/Gemfile"
      }
    }
  }
}
```

### Claude Desktop

Add to `~/Library/Application Support/Claude/claude_desktop_config.json` (macOS) or `%APPDATA%\Claude\claude_desktop_config.json` (Windows):

```json
{
  "mcpServers": {
    "rails-ai-bridge": {
      "command": "bundle",
      "args": ["exec", "rails", "ai:serve"],
      "env": {
        "BUNDLE_GEMFILE": "/absolute/path/to/your/rails/app/Gemfile"
      }
    }
  }
}
```

### Cursor / Antigravity

Cursor reads project MCP config from `.cursor/mcp.json` (global: `~/.cursor/mcp.json`), not the root `.mcp.json`. Run the install generator with `--mcp-clients=cursor` to write it, or add it manually:

```json
{
  "mcpServers": {
    "rails-ai-bridge": {
      "command": "bundle",
      "args": ["exec", "rails", "ai:serve"],
      "env": {
        "BUNDLE_GEMFILE": "${workspaceFolder}/Gemfile"
      }
    }
  }
}
```

### HTTP transport

For browser-based or remote AI clients:

```bash
rails ai:serve_http
# Starts at http://127.0.0.1:6029/mcp
```

Or auto-mount inside your Rails app (no separate process):

```ruby
RailsAiBridge.configure do |config|
  config.auto_mount = true
  config.http_path  = "/mcp"   # default
  config.http_port  = 6029     # default
  config.http_bind  = "127.0.0.1"  # default (localhost only)
end
```

Keep HTTP bound to `127.0.0.1` unless you add your own network and authentication controls. The tools are read-only, but they may still expose sensitive application structure.

Set `config.require_http_auth = true` if the endpoint must not accept anonymous traffic when no Bearer/JWT/static token strategy is configured (returns **401**). Operational notes: [mcp-security.md](mcp-security.md).

### Codex

This fork adds Codex support through `AGENTS.md`.

- Run `rails ai:bridge:codex` to regenerate Codex guidance.
- Commit `AGENTS.md` for shared repository instructions.
- Keep personal Codex preferences in `~/.codex/AGENTS.md`.

Both transports are **read-only** — they expose the same built-in tools (plus `config.additional_tools`) and never modify your app.

---

## Configuration — All Options

```ruby
# config/initializers/rails_ai_bridge.rb
RailsAiBridge.configure do |config|
  # --- Introspectors ---

  # Presets: :standard (9 core, default) or :full (all 28)
  config.preset = :standard

  # Cherry-pick on top of a preset
  config.introspectors += %i[views turbo auth api]

  # --- Context files ---

  # Context mode: :compact (default) or :full
  config.context_mode = :compact

  # Max lines for CLAUDE.md in compact mode
  config.claude_max_lines = 150

  # Output directory for context files (default: Rails.root)
  # config.output_dir = "/custom/path"

  # Anti-hallucination rules block in every generated file (default: true)
  # config.output.anti_hallucination_rules = true
  # config.output.legacy_agent_files = false   # true also writes deprecated .cursorrules, .devinrules, .codex/README.md

  # Formats regenerated by `rails ai:watch` (default: :all). Narrow to limit churn.
  # config.watcher_formats = %i[claude cursor]

  # --- MCP tools ---

  # Max response size for tool results (safety net)
  config.max_tool_response_chars = 120_000

  # Optional markdown merged into compact Copilot + Codex (default: config/rails_ai_bridge/overrides.md)
  # config.assistant_overrides_path = "config/rails_ai_bridge/overrides.md"

  # Model names shown in compact copilot-instructions / AGENTS (0 = MCP pointer only)
  # config.copilot_compact_model_list_limit = 5
  # config.codex_compact_model_list_limit = 3

  # Cache TTL for introspection results (seconds)
  config.cache_ttl = 30

  # Fingerprint / section snapshot TTL (seconds). Default is 5 — raise for HTTP MCP.
  # config.snapshot_ttl = 30

  # Cap Introspectors::PathResolver glob/file listings and the TestIntrospector
  # helper list (sorted, then taken). Default 2000.
  # config.max_files_per_path = 2000

  # --- Exclusions ---

  # Models to skip during introspection
  config.excluded_models += %w[AdminUser InternalAuditLog]

  # Primary domain models (semantic tier: core_entity in introspection + Claude rules)
  # config.core_models += %w[User Order Project]

  # Opt-in: Non-ActiveRecord models (POJO/Service classes under app/models)
  # config.introspectors << :non_ar_models

  # Paths to exclude from code search
  config.excluded_paths += %w[vendor/bundle]

  # --- Parallel introspection ---

  # Run introspectors concurrently using a fixed thread pool (requires concurrent-ruby).
  # Falls back to sequential when the AR connection pool has only one slot (e.g. transactional tests).
  # config.parallel_introspection    = true
  # config.parallel_pool_size        = 4   # upper bound; actual size = min(introspectors, pool_size)
  # config.parallel_timeout_seconds  = 10  # seconds before a future is cancelled and returns { error: }

  # --- HTTP MCP endpoint ---

  # Auto-mount Rack middleware for HTTP MCP
  config.auto_mount = false
  config.http_path  = "/mcp"
  config.http_bind  = "127.0.0.1"
  config.http_port  = 6029

  # Optional: reject HTTP when no auth strategy is configured (see docs/mcp-security.md)
  # config.require_http_auth = true

  # Code search guardrails
  # config.search_code_pattern_max_bytes = 2048
  # config.search_code_timeout_seconds = 5.0  # 0 disables timeout

  # Nested MCP HTTP options (rate limit profile, post-auth authorize, etc.)
  # config.mcp.security_profile = :balanced  # :strict | :balanced | :relaxed
  # config.mcp.authorize = ->(_context, _request) { true }
end
```

Introspection listings and caches stay bounded by default: `cache_ttl` is **30s**
for cached introspection results, `snapshot_ttl` is **5s** for the fingerprint /
section snapshot (do not raise the default globally — set `config.snapshot_ttl = 30`
on a long-lived HTTP MCP process if consecutive tool calls should skip filesystem
walks), `max_files_per_path` is **2000** (`Introspectors::PathResolver#glob_for` / `#files_for`
and the `TestIntrospector` helper list sort then take), and `parallel_introspection` is **off**.

### Options reference

The settings `confidence_tags_enabled`, `prism_enabled`, and `prism_max_files` work at the top level, such as `config.confidence_tags_enabled`, and on the sub-object, such as `config.static_analysis.confidence_tags_enabled`. Both paths write the same setting, so the last assignment wins.

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `preset` | Symbol | `:standard` | Introspector preset (`:standard` or `:full`) |
| `introspectors` | Array | 9 core symbols | Which introspectors to run |
| `context_mode` | Symbol | `:compact` | `:compact` or `:full` |
| `claude_max_lines` | Integer | `150` | Max lines for CLAUDE.md in compact mode |
| `max_tool_response_chars` | Integer | `120_000` | Safety cap for MCP tool responses |
| `cache_ttl` | Integer | `30` | Cache TTL in seconds for introspection results |
| `snapshot_ttl` | Integer | `5` | Fingerprint / section snapshot TTL in seconds; raise for HTTP MCP, keep 5s for CLI |
| `max_files_per_path` | Integer | `2000` | Max paths returned by `Introspectors::PathResolver#glob_for` / `#files_for` and in the `TestIntrospector` helper list (sorted, then taken) |
| `excluded_models` | Array | internal Rails models | Models to skip |
| `core_models` | Array | `[]` | Model names tagged as `core_entity` in introspection output and `.claude/rules/rails-context.md`. Used by `RailsAiBridge::Introspectors::ModelSemanticClassifier` to mark primary domain models. |
| `introspectors` | Array | 9 core symbols | Which introspectors to run. Add `:non_ar_models` to include non-ActiveRecord classes under `app/models`. |
| `excluded_paths` | Array | `node_modules tmp log vendor .git` | Paths excluded from code search |
| `output_dir` | String | `nil` (Rails.root) | Where to write context files |
| `auto_mount` | Boolean | `false` | Auto-mount HTTP MCP endpoint |
| `allow_auto_mount_in_production` | Boolean | `false` | Must be `true` for `auto_mount` in production; otherwise boot raises `ConfigurationError`. Production also needs an auth strategy. |
| `enable_data_tools` | Boolean | `false` | Register `rails_query` + `rails_read_logs` (live DB/log access) |
| `http_path` | String | `"/mcp"` | HTTP endpoint path |
| `http_bind` | String | `"127.0.0.1"` | HTTP bind address |
| `http_port` | Integer | `6029` | HTTP server port |
| `require_http_auth` | Boolean | `false` | HTTP **401** when no MCP auth strategy configured |
| `search_code_pattern_max_bytes` | Integer | `2048` | Max `rails_search_code` pattern size |
| `search_code_timeout_seconds` | Float | `5.0` | Per-search wall clock (`0` = off) |
| `rate_limit_max_requests` | Integer / nil | profile | Per-IP HTTP limit (`0` disables); not shared across workers |
| `rate_limit_window_seconds` | Integer | `60` | Sliding window for rate limit |
| `http_log_json` | Boolean | `false` | Structured JSON log line per HTTP MCP response |
| `server_name` | String | `"rails-ai-bridge"` | MCP server name |
| `assistant_overrides_path` | String | `nil` → `config/rails_ai_bridge/overrides.md` | Markdown merged into compact Copilot + Codex |
| `copilot_compact_model_list_limit` | Integer | `5` | Max model rows in copilot-instructions (`0` = none) |
| `codex_compact_model_list_limit` | Integer | `3` | Max model rows in `AGENTS.md` (`0` = none) |
| `watcher_formats` | Symbol / Array | `:all` | Formats regenerated by `rails ai:watch`. Set to e.g. `%i[claude cursor]` to skip formats you don't use during active development. |
| `anti_hallucination_rules` | Boolean | `true` | Include the shared `## Anti-hallucination rules` block in every generated context file (markdown near the top; `.ai-context.json` as an `anti_hallucination_rules` key) |
| `legacy_agent_files` | Boolean | `false` | Also write the deprecated `.cursorrules`, `.devinrules`, and `.codex/README.md`. Removed in 6.0. |
| `context_layout` | Symbol | `:per_assistant` | `:per_assistant` writes a full file per assistant (5.5 behavior). `:agents_md` (opt-in) makes `AGENTS.md` the one full file: CLAUDE.md's generated block becomes `@AGENTS.md` (text outside it is kept), the Cursor `rails-project.mdc` and Devin `rails-context.md` summaries are not written, and `.claude/rules/rails-schema.md` / `rails-models.md` get `paths:` frontmatter. GEMINI.md and Copilot keep full bodies. Files left from the default layout are not deleted. |
| `context_byte_budget` | Integer / nil | `nil` | Byte cap for the compact `AGENTS.md`, next to `claude_max_lines`. Only under `context_layout = :agents_md` in compact mode. |
| `omit_tool_table_with_mcp` | Boolean | `false` | When `.mcp.json` exists in the output dir, replace the MCP tool table with a short pointer and skip the `rails-mcp-tools` rule files (assistants list MCP tools themselves). Only under `context_layout = :agents_md` in compact mode. |
| `excluded_tools` | Array | `[]` | Built-in MCP tool names not registered (e.g. `%w[rails_search_code]`). Unknown names raise `ConfigurationError` with a suggestion when the MCP server is built. |
| `next_call_hints` | Boolean | `false` | MCP tool answers end with one short static hint naming a useful next tool. JSON answers (`format: "json"`, `rails_query`, `rails_read_logs`) never get one. |
| `parallel_introspection` | Boolean | `false` | Run introspectors concurrently using a `Concurrent::FixedThreadPool`. Requires `concurrent-ruby` (already a Rails transitive dep). Automatically disabled when the ActiveRecord connection pool has only one slot. |
| `parallel_pool_size` | Integer | `4` | Upper bound on pool threads. Actual size is `min(introspector_count, parallel_pool_size)` — no idle threads are created. Only relevant when `parallel_introspection` is `true`. |
| `parallel_timeout_seconds` | Integer | `10` | Seconds each future may run before being cancelled. Timed-out introspectors return `{ error: "timed out after Ns" }`. Also used as the `wait_for_termination` grace period. Only relevant when `parallel_introspection` is `true`. |
| `static_analysis` | `RailsAiBridge::Config::StaticAnalysis` | built in | Sub-object for the confidence and Prism settings below, such as `config.static_analysis.confidence_tags_enabled` |
| `confidence_tags_enabled` | Boolean | `true` | Adds tags and footers to single-controller output at any `detail` level, to full-detail `rails_get_controllers` output, to the controller section of full-detail `rails_get_context` output, and to full-detail `rails_get_view` output. Summary and standard list output (no `controller:` argument) has no tags or footers. Schema and model tags are always on. |
| `prism_enabled` | Boolean | `false` | Turns on the Prism pass. Strong params that Prism finds as methods in the controller source render as `[VERIFIED]`. Needs Prism, a default gem on Ruby 3.3+. |
| `prism_max_files` | Integer | `500` | Caps the files the Prism pass reads per introspection run. |

### Tool-call observability

Every MCP invocation emits `rails_ai_bridge.tool.call` through
`ActiveSupport::Notifications`. Its payload keeps `tool_name` and `arguments` and
adds `success` plus `error_class`. `success` is false for an MCP error response or
a raised exception; `error_class` is populated only for raised exceptions. Use the
notification event's duration instead of adding timing labels, and avoid exporting
raw `arguments` because they may contain application data.

```ruby
ActiveSupport::Notifications.subscribe("rails_ai_bridge.tool.call") do |*args|
  event = ActiveSupport::Notifications::Event.new(*args)
  payload = event.payload

  Rails.logger.info(
    event: event.name,
    tool: payload[:tool_name],
    success: payload[:success],
    error_class: payload[:error_class],
    duration_ms: event.duration.round(1)
  )
end
```

This example intentionally excludes `payload[:arguments]`.

---

## Introspectors — Full List

### Standard preset (9 introspectors)

These run by default. Fast and cover core Rails structure.

| Introspector | What it discovers |
|-------------|-------------------|
| `schema` | Tables, columns, types, indexes, foreign keys, primary keys. Falls back to `db/schema.rb` parsing when no DB connected. |
| `models` | Associations, validations, scopes, enums, callbacks, concerns, instance methods, class methods. Source-level macros: `has_secure_password`, `encrypts`, `normalizes`, `delegate`, `serialize`, `store`, `generates_token_for`, `has_one_attached`, `has_many_attached`, `has_rich_text`, `broadcasts_to`. **Semantic tier** per model: `core_entity` (from `config.core_models`), `pure_join` / `rich_join` (through join tables), or `supporting`. |
| `routes` | All routes with HTTP verbs, paths, controller actions, route names, API namespaces, mounted engines. |
| `jobs` | ActiveJob classes with queue names. Mailers with action methods. Action Cable channels. |
| `gems` | 70+ notable gems categorized: auth, background_jobs, admin, monitoring, search, pagination, forms, file_upload, testing, linting, security, api, frontend, utilities. |
| `conventions` | Architecture patterns (MVC, service objects, STI, polymorphism, etc.), directory structure with file counts, config files, detected patterns. |
| `controllers` | Actions, inherited filters (before/after/around with only/except and defining class), strong params methods, parent class, API controller detection, concerns. Source-derived metadata honors the configured logical `app/controllers` path. |
| `tests` | Test framework (rspec/minitest), factories/fixtures with locations and counts, system tests, CI config files, coverage tool, test helpers, VCR cassettes. |
| `migrations` | Total count, schema version, pending migrations, recent migration history with detected actions (create_table, add_column, etc.), migration statistics. |

**Standard opt-in:** `non_ar_models` — Ruby classes under the configured logical `app/models` Rails path that are not subclasses of `ActiveRecord::Base`, tagged **`[POJO/Service]`** in `rails_get_model_details` listings and Claude `rails-models.md`. Included in `:full`; add it manually when staying on `:standard`. Uses `Object.const_source_location` after eager load and reports stable logical paths instead of absolute custom directories.

### Full preset (28 introspectors)

Includes all standard introspectors plus:

| Introspector | What it discovers |
|-------------|-------------------|
| `non_ar_models` | Ruby classes under the configured logical `app/models` path that are not subclasses of `ActiveRecord::Base`, tagged **`[POJO/Service]`** in model listings. |
| `stimulus` | Stimulus controllers with targets, values (with types), actions, outlets, classes. Extracted from JS/TS files under the configured logical `app/javascript/controllers` path. |
| `views` | Layouts, templates grouped by controller, partials (per-controller and shared), helpers with methods, template engines (erb, haml, slim), view components. Honors configured logical `app/views`, `app/helpers`, and `app/components` paths. |
| `turbo` | Turbo Frames (IDs and files), Turbo Stream templates, model broadcasts (`broadcasts_to`, `broadcasts`). Honors configured logical `app/views` and `app/models` paths. |
| `i18n` | Default locale, available locales, locale files with key counts, backend class, parse errors. |
| `config` | Cache store, session store, timezone, middleware stack, initializers, credentials keys, CurrentAttributes classes from the configured logical `app/models` path. |
| `active_storage` | Attachments (has_one_attached, has_many_attached per model), storage services, direct upload config. Attachment and direct-upload scans honor configured `app/models`, `app/views`, and `app/javascript` paths. |
| `action_text` | Rich text fields (has_rich_text per model), Action Text installation status. Model scans honor the configured logical `app/models` path. |
| `auth` | Devise models with modules, Rails 8 built-in auth, has_secure_password, Pundit policies, CanCanCan, CORS config, CSP config. Model and policy scans honor configured `app/models` and `app/policies` paths. |
| `api` | API-only mode, API versioning (from directory structure), serializers (Jbuilder, AMS, etc.), GraphQL (types, mutations), rate limiting (Rack::Attack). View, serializer, GraphQL, and controller scans honor configured Rails paths. |
| `rake_tasks` | Custom rake tasks in `lib/tasks/` with names, descriptions, namespaces, file paths. |
| `assets` | Asset pipeline (Propshaft/Sprockets), JS bundler (importmap/esbuild/webpack/vite), CSS framework, importmap pins, manifest files. |
| `devops` | Puma config (threads, workers, port), Procfile entries, Docker (multi-stage detection), deployment tools, health check routes. |
| `action_mailbox` | Action Mailbox mailboxes with routing patterns. |
| `seeds` | db/seeds.rb analysis (Faker usage, environment conditionals), seed files in db/seeds/, models seeded. |
| `middleware` | Custom Rack middleware in app/middleware/ with detected patterns (auth, rate limiting, tenant isolation, logging). Full middleware stack. |
| `engines` | Mounted Rails engines from routes.rb with paths and descriptions for 23+ known engines (Sidekiq::Web, Flipper::UI, PgHero, ActiveAdmin, etc.). |
| `multi_database` | Multiple databases, replicas, sharding config, model-specific `connects_to` declarations. database.yml parsing fallback. |
| `code_intelligence` | Local code-intelligence index state (`.codegraph/`, `graphify-out/`); see [Code intelligence indexes](#code-intelligence-indexes). |

**Opt-in extras (in no preset):** add these with `config.introspectors += %i[...]`.

| Introspector | What it discovers |
|-------------|-------------------|
| `database_stats` | PostgreSQL approximate row counts via `pg_stat_user_tables`, bucketed as `small`, `medium`, `large`, or `hot`. Requires PostgreSQL. |
| `semantic` | Rubydex semantic analysis; see [Rubydex Integration](#rubydex-integration-semantic-code-analysis). |

### Enabling the full preset

```ruby
config.preset = :full
```

### Cherry-picking introspectors

```ruby
# Start with standard, add specific ones
config.introspectors += %i[views turbo auth api stimulus]

# Or build from scratch
config.introspectors = %i[schema models routes gems auth api]
```


### Keeping your own notes in `CLAUDE.md`

By default every `rails ai:bridge` run rewrites each provider file in full, so hand-authored
guidance is lost. Opt into **managed regions** to keep it:

```ruby
RailsAiBridge.configure do |config|
  config.output.managed_region = true
end
```

or per run: `MERGE=1 rails ai:bridge` (and `MERGE=0` to force a full rewrite).

Generated content is then confined to a marked block, and anything you write around it is
left alone:

```markdown
# House rules

Always run `bin/rubocop` before committing.

<!-- BEGIN rails-ai-bridge: generated. Edits inside this block are overwritten on `rails ai:bridge`. -->
…generated context…
<!-- END rails-ai-bridge -->
```

- **No file yet** → the marked block is written on its own.
- **Markers present** → only the block is replaced; content above and below is untouched.
- **Existing file, no markers** → the block is **appended**; your file is not clobbered.
- **Existing file that this gem generated** (its first line is the `<!-- Generated at: … -->`
  header) → replaced, not appended, so turning the flag on doesn't leave a stale second
  copy of the context above the block. If you had appended prose to that generated file,
  wrap the generated part in the markers by hand before your first run to keep it.

Markdown provider files only (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`,
`.github/copilot-instructions.md`). `.ai-context.json` never
receives markers. Freshness skipping and `ai:doctor` staleness both read through the region,
so unchanged runs are still no-ops.

**Caveats:**

- Avoid writing marker-shaped lines (`<!-- BEGIN rails-ai-bridge: … -->` or
  `<!-- END rails-ai-bridge -->`) in your own prose — the first BEGIN and the first
  following END delimit the managed region, so a stray marker in hand-authored content
  would truncate or misidentify the block.
- If you delete both markers from a file, the old generated content is treated as your
  own prose on the next run and a new block is appended. Re-add markers around the
  generated part before your next run, or delete it manually.

---

### Extending the built-ins

If you need host-app or companion-gem extensions, register them explicitly in the initializer:

```ruby
RailsAiBridge.configure do |config|
  config.additional_introspectors[:billing] = MyCompany::BillingIntrospector
  config.introspectors << :billing

  config.additional_tools << MyCompany::Tools::GetBillingContext

  config.additional_resources["rails://billing"] = {
    name: "Billing",
    description: "Billing-specific AI context",
    mime_type: "application/json",
    key: :billing
  }
end
```

Built-in MCP tools and resources now read through a shared runtime context provider, so tool calls and `rails://...` resource reads stay aligned to the same cached snapshot.

### Rubydex Integration (Semantic Code Analysis)

[Rubydex](https://github.com/Shopify/rubydex) is Shopify's high-performance Ruby static analysis toolkit. rails-ai-bridge uses rubydex out-of-the-box for semantic code understanding.

**Setup:**

Rubydex is installed automatically as a core dependency and is enabled by default.

To customize it in your initializer (`config/initializers/rails_ai_bridge.rb`):

   ```ruby
   RailsAiBridge.configure do |config|
     # config.rubydex_enabled = false # Set to false to disable semantic analysis

     # Optional: enable the semantic introspector
     config.introspectors += %i[semantic]
     # (semantic_introspector_enabled and semantic_context_depth are deprecated
     #  no-ops, removed in 6.0 — do not set them)

     # Optional: incremental re-indexing (skip unchanged files on subsequent runs)
     # config.rubydex_incremental_threshold = 0.3  # full rebuild if >30% of files changed
     # config.rubydex_persist_index = true          # survive process restarts
   end
   ```

**What you get:**

| Feature | Description |
|---------|-------------|
| `rails_search_semantic` MCP tool | Fuzzy search for classes, modules, methods, and constants with type info and locations |
| Enhanced model introspection | Semantic summaries, similar model discovery, and complexity scores for each model |
| Semantic introspector | Codebase-wide pattern detection, inheritance analysis, and complexity hotspots |
| `rails://semantic/analysis` resource | Full semantic analysis accessible via MCP resource read |
| Context file enrichment | Semantic insights automatically included in generated AI context files |
| Incremental re-indexing | Only changed files are re-parsed on subsequent calls; unchanged files are skipped |

**Internal architecture:** The `RubydexAdapter` wraps the rubydex API as a thin coordinator delegating to five single-responsibility collaborators: `Serializer` (hash conversion), `Indexer` (graph construction + source file scanning), `MethodCounter` (flat method-counting pipeline), `IndexPath` (index-path containment check), and `CodebaseStats` (codebase statistics). Incremental re-indexing is handled by the `IncrementalIndexer` service, which tracks file mtimes and triggers a full rebuild when the changed-file ratio exceeds `rubydex_incremental_threshold`. See [CONTRIBUTING.md](../CONTRIBUTING.md#project-structure) for the full project layout.

**Configuration options:**

| Option | Default | Description |
|--------|---------|-------------|
| `rubydex_enabled` | `true` | Enable rubydex integration |
| `rubydex_index_path` | `"tmp/rubydex_index"` | Path for the rubydex index (must stay within `Rails.root`) |
| `semantic_introspector_enabled` | `false` | **Deprecated, no effect; removed in 6.0.** Use `config.introspectors += %i[semantic]` |
| `semantic_context_depth` | `:standard` | **Deprecated, no effect; removed in 6.0.** |
| `rubydex_incremental_threshold` | `0.3` | Fraction of changed files (0.0–1.0) above which a full rebuild replaces incremental patching |
| `rubydex_persist_index` | `false` | Persist the mtime snapshot to disk so incremental re-indexing survives process restarts |

**Performance considerations:** Rubydex indexes your Ruby source files at startup. For large codebases, the initial indexing may take a few seconds. Subsequent calls re-use the in-memory index and only re-parse changed files, keeping re-indexing overhead proportional to churn rather than codebase size.

---

### Skill Packs

rails-ai-bridge can load **skill packs** — shared collections of agent instructions — from versioned git repositories and surface them through `rails_list_registry` and rake tasks.

```ruby
config.registry.registry_manifest_path = "config/rails_ai_bridge/registry.json"
```

Quick example manifest (`config/rails_ai_bridge/registry.json`):

```json
{
  "version": "1.0.0",
  "packs": {
    "rails": { "source": "igmarin/rails-agent-skills" },
    "core":  { "source": "igmarin/ruby-core-skills", "always_loaded": true }
  },
  "default_stack": ["core"]
}
```

Pack sources accept local paths, HTTPS URLs (`https://`), SSH URLs (`git@`), or `owner/repo` GitHub shorthands. Plain `http://` URLs are rejected. Packs can be pinned to a specific version with `"ref": "v1.2.0"`.

To prevent network timeouts from blocking your server, set `config.registry.git_timeout` (default: 30 s). To control how often cached packs are refreshed, set `config.registry.git_pull_ttl` (default: 24 h; `0` to always pull).

See [skill-registry-guide.md](skill-registry-guide.md) for the full setup guide.

---

## AI Assistant Setup

This section explains how to connect each AI client to rails-ai-bridge. Every client gets two things: **passive context files** loaded at session start, and **live MCP tools** for on-demand introspection. The combination is what makes the gem useful — the static files orient the assistant, and MCP tools answer specific questions without bloating context.

Which instruction files each assistant reads natively, its import support and MCP config location, with sources: [assistant-compatibility.md](assistant-compatibility.md).

### Claude Code

**Passive context (loaded automatically at session start):**
- `CLAUDE.md` — project overview and conventions
- `.claude/rules/*.md` — semantic layers, schema summary, model list, MCP tool reference

**MCP tools:** Auto-discovered via `.mcp.json` at the project root. No manual setup needed.

**How to verify:**
```bash
# In your project directory, Claude Code reads .mcp.json automatically.
# Ask Claude: "What rails_* MCP tools do you have available?"
# It should list: rails_get_schema, rails_get_routes, rails_get_model_details, etc.
```

**If MCP is not connecting:** Claude Code inherits your terminal's shell environment, so `rbenv`/`rvm` work automatically. If the connection still fails, check that `.mcp.json` exists at the project root and `bundle exec rails ai:serve` runs cleanly from a terminal in the same directory.

**Regenerate context:**
```bash
rails ai:bridge:claude   # CLAUDE.md + .claude/rules/
rails ai:bridge          # all formats at once
```

---

### Cursor / Grok Build

Cursor's docs now redirect to xAI's Grok Build. Its Agents Window reads `.cursor/rules/*.mdc` and `AGENTS.md`; its terminal UI reads `AGENTS.md` but not `.mdc` files. `rails ai:bridge:cursor` writes only the `.mdc` rules, so for the terminal UI generate `AGENTS.md` with `rails ai:bridge` or `rails ai:bridge:codex`.

**Passive context (loaded automatically):**
- `.cursor/rules/*.mdc` — MDC rules with activation modes:

| Rule file | Activation |
|-----------|-----------|
| `rails-engineering.mdc` | `alwaysApply: true` — every conversation |
| `rails-project.mdc` | `alwaysApply: true` — every conversation |
| `rails-models.mdc` | `globs: app/models/**` — only when editing models |
| `rails-controllers.mdc` | `globs: app/controllers/**` — only when editing controllers |
| `rails-mcp-tools.mdc` | `alwaysApply: true` — tool reference always visible |

**MCP tools:** Cursor reads `.cursor/mcp.json` (global: `~/.cursor/mcp.json`), not the root `.mcp.json`. `rails generate rails_ai_bridge:install --mcp-clients=cursor` writes it; or create it manually:
```json
{
  "mcpServers": {
    "rails-ai-bridge": {
      "command": "bundle",
      "args": ["exec", "rails", "ai:serve"],
      "env": {
        "BUNDLE_GEMFILE": "${workspaceFolder}/Gemfile"
      }
    }
  }
}
```

**Ruby version manager note:** If Cursor launches sub-processes without your shell environment (common with `rbenv` or `rvm`), MCP may fail to start. The fix is to use the HTTP transport instead:

```ruby
# config/initializers/rails_ai_bridge.rb
RailsAiBridge.configure do |config|
  config.auto_mount = true
  config.http_path  = "/mcp"
  config.http_bind  = "127.0.0.1"
end
```

Then start your Rails server (`bin/rails server`) and point Cursor to `http://localhost:3000/mcp` as a Streamable HTTP server: in `.cursor/mcp.json`, replace the generated `rails-ai-bridge` entry with `{ "url": "http://localhost:3000/mcp" }`. Remove `type`, `command` and `args`; with them present Cursor keeps starting the stdio server.

**Regenerate context:**
```bash
rails ai:bridge:cursor   # .cursor/rules/
```

---

### Devin (not supported)

> Devin is not a supported assistant: it reads `AGENTS.md`, the gem does not test it, and the `:devin` format is removed in 6.0 ([support levels](assistant-compatibility.md#support-levels)).

**Passive context (loaded automatically):**
- `.devin/rules/rails-context.md` — project overview (full version, also capped at 5,800 chars)
- `.devin/rules/rails-mcp-tools.md` — MCP tool reference
- `AGENTS.md` — Devin also reads AGENTS.md as repo-level instructions

**MCP tools:** Must be configured manually. Devin CLI reads project MCP servers from `.devin/mcp_config.json`; the Devin web app uses **Customize → MCPs** instead of a repo file.

The `:devin` format (`.devin/rules/`, `rails ai:bridge:devin`) is deprecated and will be removed in 6.0; Devin also reads `AGENTS.md`, which the `:codex` format writes.

**Step 1 — Generate the Devin context files:**
```bash
rails ai:bridge         # every format, including AGENTS.md and .devin/rules/
# or only what Devin reads:
rails ai:bridge:codex   # AGENTS.md
rails ai:bridge:devin   # .devin/rules/ (deprecated, warns; removed in 6.0)
```

**Step 2 — Create `.devin/mcp_config.json`:**
```json
{
  "mcpServers": {
    "rails-ai-bridge": {
      "command": "bundle",
      "args": ["exec", "rails", "ai:serve"],
      "cwd": "/absolute/path/to/your/rails/app"
    }
  }
}
```

Replace `/absolute/path/to/your/rails/app` with the actual absolute path. The `cwd` field is required — Devin does not inherit your terminal's working directory.

**Step 3 — Verify:**
In a Devin session, ask: "What MCP tools do you have available?" Devin should report the `rails-ai-bridge` server and list tools including `rails_get_schema`, `rails_get_routes`, `rails_get_model_details`, and others.

**Ruby version manager note:** If `bundle` is not found (common with `rbenv`/`rvm`), use the absolute path:
```json
{
  "mcpServers": {
    "rails-ai-bridge": {
      "command": "/Users/yourname/.rbenv/shims/bundle",
      "args": ["exec", "rails", "ai:serve"],
      "cwd": "/absolute/path/to/your/rails/app"
    }
  }
}
```

Or switch to the HTTP transport (see `docs/devin-setup.md` for the full Devin guide).

**Share it only if it is portable:** the `command` and `cwd` above are absolute paths on your machine. Put them in the gitignored `.devin/mcp_config.local.json`, and commit `.devin/mcp_config.json` only with entries every teammate can use (for example the HTTP transport).

**Regenerate context:**
```bash
rails ai:bridge:devin
```

See [docs/devin-setup.md](devin-setup.md) for the complete Devin guide including HTTP transport, skills integration, and troubleshooting.

---

### GitHub Copilot

**Passive context (loaded automatically):**
- `.github/copilot-instructions.md` — repo-wide instructions, loaded on every turn
- `.github/instructions/*.instructions.md` — path-scoped instructions:

| File | `applyTo` pattern | When it activates |
|------|------------------|-------------------|
| `rails-models.instructions.md` | `app/models/**/*.rb` | Editing model files |
| `rails-controllers.instructions.md` | `app/controllers/**/*.rb` | Editing controller files |
| `rails-mcp-tools.instructions.md` | `**/*` | All files |

**MCP tools:** Copilot supports MCP.
- **VS Code:** lists workspace-root `.mcp.json` (`mcpServers`) as a Copilot MCP location, and the install generator creates that file with `"type": "stdio"`. It does not merge: if `.mcp.json` already exists, Thor asks before replacing it, so add the `rails-ai-bridge` entry by hand to keep other servers. No `.vscode/mcp.json` is written: its `servers` format belongs to VS Code's Local harness, deprecated and removed in February 2027.
- **Copilot cloud (coding) agent:** MCP servers are entered as JSON in the repository settings on GitHub.com, not in a repo file. Only tools are used (no resources or prompts), and remote servers that need OAuth are not supported.

The generated `.github/instructions/rails-mcp-tools.instructions.md` still lists the `rails_*` tools. Sources: [assistant-compatibility.md](assistant-compatibility.md#sources).

**Regenerate context:**
```bash
rails ai:bridge:copilot   # .github/copilot-instructions.md + .github/instructions/
```

---

### OpenAI Codex

**Passive context:**
- `AGENTS.md` — primary context file, read by Codex at session start

**MCP tools:** Codex reads `[mcp_servers.<name>]` tables from `~/.codex/config.toml`, or from `.codex/config.toml` in a trusted project. `rails generate rails_ai_bridge:install --mcp-clients=codex` adds the `rails-ai-bridge` table.

**Regenerate context:**
```bash
rails ai:bridge:codex   # AGENTS.md
```

---

### Gemini

**Passive context:**
- `GEMINI.md` — project briefing and MCP tool reference

**MCP tools:** Gemini CLI reads `mcpServers` from `.gemini/settings.json` (or `~/.gemini/settings.json`); `rails generate rails_ai_bridge:install --mcp-clients=gemini` writes it. For the HTTP endpoint use `httpUrl` (Gemini's `url` key means SSE). Gemini Code Assist in VS Code reads `~/.gemini/settings.json`. See the [Gemini CLI MCP docs](https://geminicli.com/docs/tools/mcp-server/).

**Regenerate context:**
```bash
rails ai:bridge:gemini   # GEMINI.md
```

---

## Stack Compatibility

| Setup | Coverage | Notes |
|-------|----------|-------|
| Rails full-stack (ERB + Hotwire) | 28/28 | All introspectors relevant |
| Rails + Inertia.js (React/Vue) | ~22/28 | Views/Turbo partially useful, backend fully covered |
| Rails API + React/Next.js SPA | ~20/28 | Schema, models, routes, API, auth, jobs — all covered |
| Rails API + mobile app | ~20/28 | Same as SPA — backend introspection is identical |
| Rails engine (mountable gem) | ~15/28 | Core introspectors (schema, models, routes, gems) work |

Frontend introspectors (views, Turbo, Stimulus, assets) degrade gracefully — they report nothing when those features aren't present.

**Tip for API-only apps:**

```ruby
# Use standard preset (already perfect for API apps)
config.preset = :standard

# Or add API-specific introspectors
config.introspectors += %i[auth api]
```

---

## Diagnostics

```bash
rails ai:doctor
```

Runs 21 checks and reports an AI readiness score (0-100):

| Check | What it verifies |
|-------|------------------|
| Schema | db/schema.rb exists and is parseable |
| Models | Model files detected in app/models/ |
| Routes | Routes are mapped |
| Gems | Gemfile.lock exists and is parseable |
| Controllers | Controller files detected |
| Views | View templates detected |
| I18n | Locale files exist |
| Tests | Test framework detected |
| Migrations | Migration files exist |
| Context files | Generated context files exist |
| Bridge file freshness | Generated bridge files match the current app |
| MCP Server | MCP server can be built |
| Ripgrep | `rg` binary installed (optional, falls back to Ruby) |
| View MCP tool | `rails_get_view` is available when the app has views |
| Stimulus MCP tool | `rails_get_stimulus` is available when the app has Stimulus controllers |
| Bridge metadata | The `rails://bridge/meta` resource is registered |
| Registry | The skill registry manifest exists, is valid, and resolves |
| HTTP structured logs | `http_log_json` is on when HTTP MCP is auto-mounted |
| Security scanners | `brakeman` and `bundler-audit` are in Gemfile.lock |
| Code intelligence index | A `.codegraph/` or `graphify-out/` index, if present, is not stale |
| Introspection warnings | Introspection finished without warnings |

Each check reports **pass**, **warn**, or **fail** with fix suggestions.

---

## Watch Mode

Auto-regenerate context files when your code changes:

```bash
rails ai:watch
```

Requires the `listen` gem:

```ruby
# Gemfile
gem "listen", group: :development
```

Watches for changes in: `app/`, `config/`, `db/`, `lib/tasks/`, and regenerates only the files that changed (diff-aware, skips unchanged files).

---

## Works Without a Database

The gem gracefully degrades when no database is connected. The schema introspector parses `db/schema.rb` as text instead of querying `information_schema`.

Works in:
- CI/CD pipelines
- Claude Code sessions (no DB running)
- Docker build stages
- Read-only environments
- Any environment with source code but no running database

---

## Security

- All MCP tools are **read-only** — they never modify your application or database
- Code search uses `Open3.capture2` with array arguments — **no shell injection**
- File paths are validated against **path traversal** attacks
- Credentials and secret values are **never exposed** — only key names are introspected (unless you opt in with `expose_credentials_key_names`)
- Generated config-file listings and the `rails://conventions` MCP resource omit secret-bearing paths such as `.env*`, Rails credentials files, secret/private directories, `master.key`, and private key material
- The gem makes **no outbound network requests** unless you opt in: context providers (`context_providers.enabled`) call allowlisted MCP hosts, and skill packs with remote git sources are cloned and pulled
- File type validation prevents arbitrary file access in code search
- `max_results` is capped at 100 to prevent resource exhaustion; `pattern` length is capped (`search_code_pattern_max_bytes`); optional per-invocation timeout (`search_code_timeout_seconds`)
- Invalid regex input in the Ruby fallback path returns a controlled error response
- HTTP MCP can require a configured auth strategy (`require_http_auth`) — see [mcp-security.md](mcp-security.md) and [SECURITY.md](../SECURITY.md)
- Read-only access can still expose sensitive application structure; treat generated files and MCP responses as internal artifacts

---

## Troubleshooting

### MCP server not detected by Claude Code / Cursor

1. Check `.mcp.json` exists in project root
2. Verify it contains `"command": "bundle"` and `"args": ["exec", "rails", "ai:serve"]`
3. Restart Claude Code / Cursor

### Context files are too large

```ruby
# Switch to compact mode (default in v0.7+)
config.context_mode = :compact
```

### MCP tool responses are too large

```ruby
# Lower the safety cap
config.max_tool_response_chars = 60_000
```

### Schema not detected

- Ensure `db/schema.rb` exists (run `rails db:schema:dump` if needed)
- The gem works without a database — it parses schema.rb as text

### Models not detected

- Models must be in `app/models/` and inherit from `ApplicationRecord`
- Excluded models: `ApplicationRecord`, `ActiveStorage::*`, `ActionText::*`, `ActionMailbox::*`
- Add custom exclusions: `config.excluded_models += %w[InternalModel]`

### Ripgrep not found

Code search falls back to Ruby's `Dir.glob` + `File.read`. Install ripgrep for faster search:

```bash
# macOS
brew install ripgrep

# Ubuntu/Debian
sudo apt install ripgrep
```

### Watch mode not working

```bash
# Install listen gem
bundle add listen --group development

# Then run
rails ai:watch
```

### Tool responses show "not available"

The tool's introspector isn't in the active preset. Either:

```ruby
# Use full preset
config.preset = :full

# Or add the specific introspector
config.introspectors += %i[config]  # for rails_get_config
config.introspectors += %i[tests]   # for rails_get_test_info
```
