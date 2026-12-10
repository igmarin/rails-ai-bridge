# rails-ai-bridge — Best Practices

> For installation and a quick overview, see the [README](../README.md).
> For the full command and configuration reference, see the [Guide](GUIDE.md).

Patterns for optimal results across the supported assistants: Claude Code, Codex, Gemini, Copilot and Cursor / Grok Build.

---

## Table of Contents

- [The Two-Layer System](#the-two-layer-system)
- [Client Compatibility Matrix](#client-compatibility-matrix)
- [Token Optimization](#token-optimization)
- [Keeping Files Fresh](#keeping-files-fresh)
- [Overrides: Teaching the AI Your Team's Conventions](#overrides-teaching-the-ai-your-teams-conventions)
- [Per-Assistant Workflow Tips](#per-assistant-workflow-tips)
- [MCP Drill-Down Workflow](#mcp-drill-down-workflow)
- [Choosing the Right Preset](#choosing-the-right-preset)
- [Reading the Generated Context](#reading-the-generated-context)
- [What to Commit and What to Ignore](#what-to-commit-and-what-to-ignore)

---

## The Two-Layer System

Optimal setup uses **two complementary layers**:

| Layer | Mechanism | What it provides |
|-------|-----------|-----------------|
| **Layer 1 — Static files** | `CLAUDE.md`, `.cursor/rules/`, `AGENTS.md`, etc. | Passive project grounding on every session start |
| **Layer 2 — Live MCP** | `rails ai:serve` + `rails_*` tools | On-demand, accurate, live data when needed |

Neither layer alone is optimal:

| Setup | What you get |
|-------|-------------|
| Static files only | Passive overview — can drift with code changes |
| MCP only | Accurate live data — no passive grounding; assistant starts cold |
| **Both (recommended)** | Passive overview + on-demand depth = best coverage |

**Technical laesons:** Static files provide architectural grounding in a single pass. The MCP layer provides precise, live data (columns, routes) to eliminate guesswork.

---

## Client Compatibility Matrix

Each AI client reads different files. Knowing which files matter for your tool helps you understand what gets loaded automatically versus what requires MCP to be running.

| Client | Passive context (always loaded) | Live MCP | Notes |
|--------|---------------------------------|----------|-------|
| **Claude Code** | `CLAUDE.md`, `.claude/rules/*.md` | `.mcp.json` auto-detected | Rules injected per-session; MCP auto-wired via `.mcp.json` |
| **Cursor** | `.cursor/rules/*.mdc`, `AGENTS.md` | `.cursor/mcp.json` | `alwaysApply: true` rules loaded every turn; glob-scoped rules loaded per file |
| **Devin CLI** (not supported; reads `AGENTS.md`) | `.devin/rules/*.md`, `AGENTS.md` | Manual: `.devin/mcp_config.json` | Also reads `AGENT.md`, `.windsurfrules`, `CLAUDE.md` |
| **GitHub Copilot (VS Code)** | `.github/copilot-instructions.md` or `AGENTS.md`, `.github/instructions/*.instructions.md` | Workspace-root `.mcp.json` | `applyTo` glob patterns control which instructions file is injected |
| **OpenAI Codex** | `AGENTS.md` | `.codex/config.toml` (trusted projects) | `AGENTS.md` at repo root is the primary context source |
| **Gemini CLI / Code Assist** | `GEMINI.md` | `.gemini/settings.json` (Code Assist: `~/.gemini/settings.json`) | `GEMINI.md` provides the project briefing; MCP for live data |

Full matrix with sources: [assistant-compatibility.md](assistant-compatibility.md).

### How MCP wiring works per client

- **Claude Code**: `.mcp.json` at the project root is auto-detected. No manual setup — the client spawns `rails ai:serve` automatically.
- **VS Code (Copilot)**: reads the workspace-root `.mcp.json` the installer writes. No extra setup.
- **Cursor, Codex, Gemini CLI**: run the install generator with `--mcp-clients=cursor,codex,gemini` (or `all`) to write `.cursor/mcp.json`, `.codex/config.toml` and `.gemini/settings.json`.
- **Devin** (not supported): MCP is not auto-detected. Devin CLI reads `.devin/mcp_config.json`; the web app uses Customize → MCPs (see [docs/devin-setup.md](devin-setup.md)).
- **Copilot cloud agent**: MCP servers are configured in the repository settings on GitHub.com (tools only).

### What "always loaded" means for token budgets

Files marked as `alwaysApply: true` (Cursor) or loaded at session start are included on **every turn**. In long conversations this accumulates. Prefer:

- Short, directive files for always-on context
- Glob-scoped files for model/controller-specific detail (only injected when working on those files)
- MCP tools for deep inspection (only tokens when called)

### Built-in tools and HTTP MCP

There are **14** read-only built-in `rails_*` tools (hosts can add more via configuration). For Hotwire-heavy work, include `:views` and `:stimulus` in your introspectors so `rails_get_view` and `rails_get_stimulus` return live data. If MCP is served over HTTP beyond a locked-down localhost setup, configure authentication and read [mcp-security.md](mcp-security.md) and the repository [SECURITY.md](../SECURITY.md).

---

## Token Optimization

### Prefer glob-scoped rules over always-on rules for detail

```
.cursor/rules/rails-models.mdc       → globs: app/models/**
.cursor/rules/rails-controllers.mdc  → globs: app/controllers/**
.cursor/rules/rails-mcp-tools.mdc    → alwaysApply: true (short reference)
```

The model and controller rules only load when you have those files open — you pay the tokens only when they're relevant.

### Use `detail: "summary"` first with MCP

```ruby
# Step 1 — orient (low cost)
rails_get_schema(detail: "summary")           # → all table names + column counts

# Step 2 — drill into what matters
rails_get_schema(table: "orders")             # → full detail for one table
rails_get_model_details(model: "Order")       # → associations, validations, scopes
```

Requesting full detail for every table at once is almost never necessary and wastes context on data the assistant doesn't need yet.

### Tune list sizes for your app

Large apps can produce models lists that are too long for compact rules. Tune the limits:

```ruby
RailsAiBridge.configure do |config|
  config.copilot_compact_model_list_limit = 3   # default: 5
  config.codex_compact_model_list_limit   = 2   # default: 3
end
```

Set to `0` to omit model names entirely and point only to MCP. This is appropriate when you have 50+ models and the assistant can drill in via tools.

### Avoid duplicating guidance across files

The gem generates content in multiple files to match each client's format. If you add custom rules to `overrides.md`, keep them in **one place** and let the gem merge them — don't manually copy the same rules into `.cursorrules` and `CLAUDE.md`. Duplication increases token cost without improving context quality.

---

## Keeping Files Fresh

Generated files are **snapshots**. They reflect your app at the time you ran `rails ai:bridge`. An AI working from a schema that's 20 commits out of date will still assume the old structure exists.

### When to regenerate

Run `rails ai:bridge` after:

- Adding or removing a model
- Running a migration that changes columns or indexes
- Adding or removing a significant gem
- Changing route structure substantially
- Adding or removing Stimulus controllers or Turbo Streams
- A significant refactor that changes the architecture

**Rule of thumb:** treat `rails ai:bridge` like `bundle install` after a `Gemfile` change — a routine step, not a one-time setup. Commit the regenerated files alongside the code change.

### Auto-regeneration during active development

```bash
rails ai:watch
```

Watches for file changes and regenerates relevant context files automatically. Useful when actively adding models or routes and you want the assistant to track along in the same session.

### Checking if your context is current

```bash
rails ai:doctor
```

The doctor command runs 21 checks and prints a 0–100 AI readiness score. It flags missing or stale generated context files, an MCP server that fails to build, missing security scanners, and more. The full list is in [GUIDE.md — Diagnostics](GUIDE.md#diagnostics).

---

## Overrides: Teaching the AI Your Team's Conventions

The `config/rails_ai_bridge/overrides.md` file is where you add **team-specific rules** that the gem can't infer from code alone. This is one of the most underused features.

### What belongs in overrides.md

Good candidates for overrides:

```markdown
## Team conventions

- All service objects live in `app/services/` and follow the `.call` pattern
- Use `ApplicationRecord.transaction` never ActiveRecord `save!` chains directly
- Background jobs must be idempotent — always check before performing
- All API endpoints must return camelCase JSON (use `camelize` serializer option)
- Prefer `scope` over `where` chains in controllers
- Never use `update_column` — always go through the model's callbacks
```

### Activating overrides

The file ships with a first-line guard that prevents accidental merge:

```
<!-- rails-ai-bridge:omit-merge -->
```

**Delete this line** when you have real rules written. After deleting it, `rails ai:bridge` will merge your overrides into the Copilot and Codex outputs.

For Claude Code and Cursor, your overrides appear in a dedicated section of the generated rules files after merge.

### Warning about the stub

If `overrides.md` still has the omit-merge guard after initial setup, the gem injects **no team-specific guidance** into any client. `rails ai:doctor` does not check for this, so look at the file yourself.

### overrides.md vs client-specific customization

| What you want | Where to put it |
|---------------|----------------|
| Team-wide conventions (all clients) | `config/rails_ai_bridge/overrides.md` |
| Claude Code-specific guidance | Append to `CLAUDE.md` after regeneration |
| Cursor-specific rules | Add a `.cursor/rules/my-rules.mdc` that won't be overwritten |
| Devin-specific | Add a `.devin/rules/my-rules.md` that won't be overwritten |

The gem only overwrites files it generated. Files you create with different names are safe.

---

## Per-Assistant Workflow Tips

### Claude Code

1. `CLAUDE.md` + `.claude/rules/` load automatically via the native rules system.
2. `.mcp.json` is auto-detected — no manual MCP setup needed.
3. Use `rails_get_model_details` when writing migrations or associations — Claude Code will call it automatically if the rule instructs it to drill down first.
4. Use `CONTEXT_MODE=full rails ai:bridge:claude` for smaller apps (<30 models) to get richer passive context without MCP.

### Cursor

1. The five `.cursor/rules/*.mdc` files cover different scopes — don't collapse them into one big always-on file.
2. `rails-engineering.mdc` and `rails-project.mdc` are the always-on rules. Keep them concise (< 100 lines each).
3. `rails-models.mdc` and `rails-controllers.mdc` use glob scoping — they only fire when you have model/controller files open.
4. `.cursorrules` is deprecated by Cursor and no longer generated by default. Delete an old copy; `.cursor/rules/` and `AGENTS.md` replace it.
5. Cursor reads MCP config from `.cursor/mcp.json`, not the root `.mcp.json`; `--mcp-clients=cursor` on the install generator writes it.

### Devin (not supported)

Devin still reads `AGENTS.md`, but the gem no longer tests it and the `:devin` format is removed in 6.0. The notes below are kept for existing setups.

1. Devin does not read `.devinrules`, so the gem no longer generates it. Context goes into `AGENTS.md` and `.devin/rules/`.
2. Devin also reads `AGENTS.md` — run `rails ai:bridge` (not just `rails ai:bridge:devin`) to keep both files current.
3. MCP requires a manual one-time step: create `.devin/mcp_config.json` (Devin CLI) with an absolute `cwd` path, or add the server under Customize → MCPs in the web app. See [docs/devin-setup.md](devin-setup.md) for the exact JSON.
4. If `bundle` is not on `PATH` (common with rbenv/rvm in Devin's environment), use the absolute shim path or switch to the HTTP transport (`rails ai:serve_http`).
5. Devin follows the "summary first, drill down" pattern well — the generated `.devin/rules/rails-mcp-tools.md` teaches it this workflow automatically.

### GitHub Copilot

1. `.github/copilot-instructions.md` is the primary passive context (capped at 500 lines).
2. `.github/instructions/` files use `applyTo:` glob patterns — they're injected only for relevant files.
3. Copilot supports MCP: VS Code lists workspace-root `.mcp.json` (`mcpServers`) as a Copilot MCP location, and the cloud agent takes MCP servers from repository settings on GitHub.com. The tool reference in the instructions file still lists the `rails_*` tools.
4. Tune `copilot_compact_model_list_limit` to keep the instructions file from growing too large.

### OpenAI Codex

1. `AGENTS.md` is the entry point — Codex reads this at task start.
2. Keep personal preferences in `~/.codex/AGENTS.md`; use the repository `AGENTS.md` for shared guidance.
3. Configure MCP in `.codex/config.toml` (`[mcp_servers.rails-ai-bridge]`, trusted projects only; `--mcp-clients=codex` writes it) or `~/.codex/config.toml` so Codex can call the live `rails_*` tools.
4. Codex benefits most from explicit conventions (test patterns, service object structure) — make sure `overrides.md` is activated.

### Gemini

1. `GEMINI.md` is the primary briefing file — equivalent to `CLAUDE.md` for the Gemini ecosystem.
2. When using Gemini CLI with MCP support, configure `bundle exec rails ai:serve` as a stdio MCP server.
3. Gemini benefits from directive headers — `GEMINI.md` opens with explicit behavioral rules that tell it how to use the MCP tools.

---

## MCP Drill-Down Workflow

The `rails_*` tools follow a consistent pattern across all clients that support MCP:

```
1. Start broad — use detail: "summary"
   rails_get_schema(detail: "summary")        → all tables, column counts only

2. Identify what matters for the task
   rails_get_schema(table: "users")           → full users table detail

3. Understand the model layer
   rails_get_model_details(model: "User")     → associations, validations, scopes, enums

4. Check routes when needed
   rails_get_routes(controller: "users")      → only routes for this controller

5. Search code for specific patterns
   rails_search_code(pattern: "before_action :authenticate")

6. Semantic search when you need codebase-level understanding
   rails_search_semantic(query: "UserService") → type-aware declaration search
```

This pattern is referenced in every generated client file. The assistant learns it passively from the static rules — you don't need to instruct it manually.

When `rails_search_code` isn't structural enough, `rails_search_semantic` uses rubydex to search declarations by type (class, module, method, constant), returning structured results with ancestors, descendants, and file locations. It's most useful when you need to understand relationships — for example, finding all subclasses of a base model or locating every definition of a specific method name.

### When MCP is unavailable

If the MCP server isn't running (CI, Docker build stages, locked environments), the generated static files still provide a useful baseline. The gem parses `db/schema.rb` as text when no database is connected. The assistant won't have live data but will have the latest committed snapshot.

To verify the MCP server can start:

```bash
rails ai:doctor   # reports "MCP server failed to build" if it can't
```

---

## Choosing the Right Preset

| Preset | Introspectors | Best for |
|--------|--------------|---------|
| `:standard` (default) | 9 core | Most apps — schema, models, routes, jobs, gems, conventions |
| `:full` | 28 | Full-stack apps where frontend, auth, API, and DevOps context matter |

Add targeted introspectors on top of `:standard` when you only need a few extras:

```ruby
config.preset = :standard
config.introspectors += %i[views auth api tests]
```

The `tests` introspector is particularly valuable — it tells the AI your test framework (RSpec vs Minitest), factory setup (FactoryBot vs fixtures), and CI config. Without it, the AI may generate Minitest assertions in an RSpec project.

For large PostgreSQL apps, consider adding `database_stats` when row-volume hints matter:

```ruby
config.introspectors += %i[database_stats]
```

It uses PostgreSQL's approximate table statistics and renders only coarse buckets (`small`, `medium`, `large`, `hot`). Keep it opt-in for regulated apps or environments where table-volume metadata is sensitive.

## Reading the Generated Context

Compact generated files are ordered for action, not inventory completeness:

- Core entities from `config.core_models` are intentionally promoted.
- Models with more associations, validations, callbacks, scopes, routed endpoints, recent migrations, or optional hot-table signals appear earlier.
- Endpoint focus highlights busy controllers and points the assistant to `rails_get_routes(controller:"...", detail:"summary")`.
- Full schema, route, and model details stay behind MCP tools to avoid always-on token bloat.

Use this ordering as a starting point, not a replacement for live checks. When a change touches data access, ask the assistant to verify the exact table, route, or model through MCP before editing.

---

## What to Commit and What to Ignore

**Commit these** — your whole team benefits:

```
CLAUDE.md
AGENTS.md
GEMINI.md
.cursor/rules/
.devin/rules/
.github/copilot-instructions.md
.github/instructions/
.mcp.json
config/rails_ai_bridge/overrides.md   ← commit even when stub; remove guard when ready
```

**Ignore these** — generated cache, not useful to commit:

```
.ai-context.json    ← added to .gitignore by the install generator automatically
coverage/
```

The install generator handles `.gitignore` for `.ai-context.json`. The rest are safe to commit. Large teams can add a `rails ai:bridge` step to their onboarding scripts so new developers get fresh context immediately.
