# rails-ai-bridge 5.5.0: currency, performance, quality, and what to build beyond MCP

Date: 2026-12-07. Read-only assessment. No tracked files were edited, and `Gemfile.lock` was checked byte-for-byte against a copy after every bundler command (unchanged). One stray untracked `private/` log directory, created by my first bench attempt, was deleted again. `git status` is clean.

Machine: Apple Silicon, 24 cores, Ruby 4.0.10 (2026-11-19), Bundler 4.0.20, Rails 8.1.4.1, mcp 1.13.0, rubydex 0.4.4.

---

## Part A: currency

| Item | Current | Latest / status (source) | Verdict |
|---|---|---|---|
| `required_ruby_version` | `>= 3.2.0` | Ruby 3.2 reached EOL on 2026-04-01; 3.3 is security-only until 2027-03-31 (ruby-lang.org/en/downloads/branches) | Raise to `>= 3.3` in the next minor. This also lets you drop the simplecov branch in the Gemfile and the mutation-Gemfile workaround. |
| Ruby 4.0 | CI canary, `continue-on-error` | The full suite passes locally on 4.0.10: **4076 examples, 0 failures** | Make it a blocking matrix entry. |
| `railties` | `>= 7.1, < 10.0` | Rails 8.1.4.1 (2026-11-04) is the latest; there is no 8.2 or 9.0 prerelease on rubygems. The maintenance page lists only 8.1 (security fixes until 2027-10-10) and 8.0 (security fixes ended 2026-11-07). 7.1 and 7.2 are no longer listed; their exact EOL dates are not verified. | Keep the constraint for users. Trim the CI matrix (see below). Consider `>= 7.2` as the floor. |
| `mcp` | `>= 1.3, < 2.0`; lock 1.13.0 | 1.13.0, released 2026-12-03, is the latest (rubygems API). It supports protocol versions 2026-07-28, 2025-11-25, 2025-06-18, 2025-03-26 and 2024-11-05. | Current. Raise the floor to `>= 1.12` or `>= 1.13`: a floor of 1.3 promises a CI combination nobody tests. |
| MCP spec | – | The latest revision is **2026-07-28**: stateless (no `initialize`, no session ID), mandatory `server/discover`, `subscriptions/listen` replaces `resources/subscribe`, `InputRequiredResult` replaces server-initiated elicitation and sampling, required `ttlMs`/`cacheScope` on list/read, deterministic `tools/list` order recommended, Roots/Sampling/Logging deprecated (modelcontextprotocol.io/specification/2026-07-28/changelog). | The server doesn't pin a protocol version; the SDK negotiates. Since 1.12, the SDK's own concerns (resource validation) pass: the suite is green and `Server#build` works. Our tool order is a frozen array, so it is already deterministic. |
| `rubydex` | `~> 0.4.0` (0.4.4) | Not checked for newer releases. | Check before release. A pre-1.0 Shopify gem pinned to a patch range is a churn risk. |

**CI matrix** (`.github/workflows/ci.yml`): Ruby 3.2/3.3/3.4 × Rails 7.1/7.2/8.0/8.1 minus exclusions, plus a 4.0/8.1 canary. That is 11 jobs, at least 6 of them on unsupported Ruby or Rails versions. Proposed matrix: Ruby 3.3/3.4/4.0 × Rails 7.2/8.1 (plus 8.0 if you want), with 4.0 blocking. Lint and quality run on 3.3, so move them to 3.4 or 4.0. `actions/checkout@v7` is fine.

**`bundle outdated --only-explicit`**: only `reek 6.5.0 -> 6.6.0`, held back on purpose by the RubyCritic pin. Everything else is current.

**Deprecated APIs and warnings**
- No Ruby or Rails deprecation warnings appear in the suite log.
- 53 copies of `already initialized constant RailsAiBridge::STATUS_ICONS`: `lib/rails_ai_bridge/tasks/rails_ai_bridge.rake:20` defines the constant at the top level of a rake file that gets loaded more than once. Fix it with `STATUS_ICONS ||=`-style guarding, or move it into a module (S).
- The SDK deprecated Roots, Sampling and Logging (SEP-2577). The gem uses none of them; grep confirms.

---

## Part B: performance (measured)

**Setup.** `spec/internal` was copied to the scratchpad. `app/helpers/application_helper_spec.rb` was removed from the copy (see the quality finding), and the copy was booted with Combustion using `:active_record, :action_controller, :action_view, :active_job, :action_mailer`. Each mode ran in a fresh process.

Commands (from `/private/tmp/claude-501/s/323986327908/scratchpad`):
```
export BUNDLE_GEMFILE=/Users/igmarin/Developer/Personal/rails-ai-bridge/Gemfile RAILS_ENV=test APP_PATH=internal
bundle exec ruby bench.rb standard|full|server          # 3 runs each for standard and full
PRESET=standard|full bundle exec ruby bench.rb generate # fresh copy of internal/ before each
bundle exec ruby probe2.rb on|off                       # full preset, rubydex enabled or disabled
bundle exec ruby probe3.rb standard|full                # ContextProvider cache hit, StaticApp timing
```
Scripts: `/private/tmp/claude-501/s/323986327908/scratchpad/bench.rb`, `/private/tmp/claude-501/s/323986327908/scratchpad/probe2.rb`, `/private/tmp/claude-501/s/323986327908/scratchpad/probe3.rb`.

| Metric | `:standard` (9 introspectors) | `:full` (28) |
|---|---|---|
| `require 'rails_ai_bridge'` (with combustion) | 206–231 ms | 205–220 ms |
| Rails boot of the dummy app | 717–736 ms | 713–727 ms |
| Cold `RailsAiBridge.introspect` (first call in process) | **118–122 ms** | **156–169 ms** |
| Repeat `introspect` (uncached re-run; `introspect` bypasses the cache) | 31–33 ms | 75–80 ms |
| Most expensive introspectors (repeat run) | models 23, routes 3, schema 2 | models 24, code_intelligence 14, non_ar_models 13, routes 3 |
| Context JSON size (token proxy) | 15,710 B (about 4k tokens) | 20,358 B (about 5k tokens) |
| `ContextProvider.fetch` cold → cache hit | 33 ms → 0.0 ms | 85 ms → 0.0 ms |
| `generate_context(format: :all)` cold (19 files written) | 137 ms | 174 ms |
| Second `generate_context`, nothing changed (19 files skipped) | 46 ms | 84 ms |
| MCP `Server#build` (20 tools) | 55–63 ms | – |
| First `GetSchema(detail: summary)` → second | 10 ms → 0.0 ms | – |
| `Fingerprinter.snapshot` | 0.6 ms | – |
| `StaticApp` introspection (schema, gems, tests, migrations, conventions), no boot | 3.1 ms | 4.5 ms |

Rubydex on and off, full preset: models drops from 24.0 ms to 11.2 ms, and a repeat run from about 63–83 ms to about 49–69 ms. **Rubydex semantic enrichment is about half the cost of the models introspector, even with only 6 models.**

**How to read this.** The dummy app has 6 AR models and few routes, so absolute numbers are small. What matters is how costs scale and where they sit:

1. **Boot dominates.** About 930 ms of require plus boot comes before anything else; introspection is 120–170 ms on top. For MCP this is paid once. For any CLI-per-call design it is paid on every call, unless the call uses `StaticApp` (3–5 ms of work, no boot).
2. **Suspected O(models × related) cost in rubydex enrichment** (`lib/rails_ai_bridge/introspectors/model_semantic_enrichment.rb`). For each model it calls `get_declaration` twice (summary and complexity, each building a `detailed_declaration_to_hash`) and runs `adapter.ancestors(name).flat_map { adapter.descendants(ancestor) }`. For any app model, `descendants("ApplicationRecord")` returns every model, so the total work is quadratic in model count. This is inferred from the code and **not measured on a large app**. Fix (S): memoize the declaration hash and `descendants(ancestor)` per introspection run, and skip ancestors such as `ApplicationRecord`, `ActiveRecord::Base` and `Object`.
3. **`generate_context` never uses the cache.** It calls `introspect(app)` directly (`lib/rails_ai_bridge.rb:66`). A no-op regeneration still costs a full introspection (46/84 ms here), and the watcher and any hook-driven regeneration pay it every time. Fix (S): route it through `ContextProvider.fetch` (already fingerprint- and TTL-aware), or short-circuit when `Fingerprinter.source_fingerprint` matches the freshness header already in the files.
4. **The `Fingerprinter` mtime walk is cheap (0.6 ms) and is already TTL-cached**, through `CachedSnapshot` with a 5 s default. `ToolResultCache` is opt-in (`tool_result_cache_ttl` defaults to off) and keys only on arguments plus the app, not the fingerprint. After a file change, a cached tool result can be up to one TTL stale even though `ContextProvider` has already invalidated. Low priority: `ContextProvider` caching already yields 0.0 ms hits, so the second cache layer adds little. Either key it on the fingerprint or document the staleness.
5. **`models` and `non_ar_models` each call `@app.eager_load!` and swallow failures.** In my first, misconfigured run (no ActionMailer), eager loading raised `NameError` on every call. The introspector reported **0 models** without any error, and the run looked 70x faster. A real app with one broken file gets the same silent empty result. See the quality section.
6. The existing perf baseline (`spec/support/perf_baseline.rb`) times only `only: %i[schema routes]`, the Codex serializer and `GetSchema`. It never times the models introspector, the full preset or generation, which is where the cost is. Add `introspect(:full)` and `generate_context` to it (S).

---

## Part C: quality

| Check | Result | Command |
|---|---|---|
| Specs | **4076 examples, 0 failures**, 15 pending/skipped mentions | `bundle exec parallel_rspec` |
| Suite wall time | **30.3 s** (24 workers; 54 s user, 303 s sys) | `time bundle exec parallel_rspec` |
| Line coverage | **96.73%** (10265/10611) | SimpleCov, merged from the parallel run |
| Branch coverage | **90.83%** (3381/3722), against a minimum gate of 90 | `spec/spec_helper.rb` sets `minimum_coverage line: 90, branch: 90` under CI/COVERAGE |
| RuboCop | **0 offenses**, 2.4 s | `bundle exec rubocop --parallel --format offenses` |
| Mutation testing | Mutant 0.17 (`usage: opensource`) via `Gemfile-mutation` and `.mutant.yml`. The workflow runs on PRs, is advisory (`continue-on-error`), uses `--fail-fast`, and covers 13 subjects: registry, 3 tools, the search validator, `ViewFileAnalyzer`, `ExclusionHelper` and the Codex serializer. Introspectors and `ContextProvider`/caching are not covered. Not run here, because it takes minutes per subject. | `.github/workflows/mutation.yml` |
| Other CI gates | Reek, ArchSpec, YARD coverage, perf job (advisory) | `ci.yml` lint/quality/perf jobs |

**Findings**
1. **Introspection failures can be silent** (medium). `ModelIntrospector#eager_load_models!` rescues `StandardError` and returns nil. If eager loading fails partway, models are silently missing (0 models in my repro). It also misses `LoadError`/`ScriptError`: a file in an autoload path that raises `LoadError` escapes the introspector entirely, even though the project rule says introspectors never raise. My first bench run crashed for exactly this reason (`application_helper_spec.rb` requires `spec_helper`). Fix (S): rescue `StandardError, ScriptError`, and put a `warnings:`/`eager_load_error:` key in the result so the doctor and agents can see that the context is partial.
2. `spec/internal/app/helpers/application_helper_spec.rb` is **tracked inside the dummy app's autoload path**. It breaks `eager_load!` outside RSpec. Move it to `spec/` (S).
3. 53 `STATUS_ICONS` redefinition warnings (see Part A).
4. Branch coverage sits only 0.8 points above its gate, so a few untested branches will fail CI.
5. The mutation scope skips the code most likely to rot silently: introspectors, `ContextProvider`, `Fingerprinter`, `ToolResultCache`.

---

## Part D: beyond MCP (late-2026 ecosystem)

Verified context, from primary sources fetched 2026-12-07 by a research subagent:
- **Agent Skills:** Claude Code skills are `SKILL.md` folders under `.claude/skills/`, `~/.claude/skills` or `<plugin>/skills/`, loaded progressively (only name and description stay in context) (code.claude.com/docs/en/skills). Claude Code says it follows the open standard at agentskills.io.
  - Codex reads `.agents/skills` and `~/.agents/skills` (learn.chatgpt.com/docs/build-skills).
  - Cursor reads `.agents/skills`, `.cursor/skills`, and `.claude/skills`/`.codex/skills` for compatibility (docs.grok.com/build/agents-window/skills). The report that Cursor was renamed "Grok Build" comes from the press only and is not verified.
- **Claude Code plugins:** `.claude-plugin/plugin.json` can bundle `skills/`, `agents/`, `hooks/hooks.json`, `.mcp.json` and `bin/` (bin goes on PATH). Hooks include `SessionStart`, `PostToolUse`, `FileChanged` and `PreCompact`; `additionalContext` works on SessionStart, PostToolUse and others (code.claude.com/docs/en/plugins-reference, /hooks).
- **CLI vs MCP:** Anthropic's "Code execution with MCP" (2025-11-04) shows that up-front tool definitions are a major token cost. Claude Code defers MCP tools by default (tool search). The main competitor, **rails-ai-context 5.39.2** (2026-12-06, releasing almost daily), now advertises "35 live tools via MCP server *or CLI*". I found no broader survey of a CLI-over-MCP trend.

Ranked by value per effort:

### 1. CLI-first query mode: `rails ai:query <section> --json` (High value, M)
- **Why:** Agents in all three tools already run shell commands. A CLI needs no `.mcp.json`, no server process and no tool-definition tokens, and its output can be piped. The competitor ships it.
- **The cost to design around is boot:** about 930 ms per call measured. Options:
  - `--static`: the `StaticApp` path, 3–5 ms of work, no boot; covers schema, gems, tests, migrations and conventions.
  - Read the last generated `.ai-context.json`.
  - A full boot only for model, route and controller sections.
- **Files:** a new `exe/rails-ai-bridge` (Thor is already a dependency; there is no `exe/` dir yet, though the gemspec's `bindir` is set), `lib/rails_ai_bridge/tasks/rails_ai_bridge.rake` (follow the `ai:skills:list[json]` / `FORMAT=json` pattern; `ai:inspect` prints emoji text only), and a small `lib/rails_ai_bridge/cli.rb` that reuses the tool classes' `call` and serializes `structured_content`/text.

### 2. Ship an Agent Skill for the host app (High value, S)
- **What:** The install generator writes `.claude/skills/rails-app/SKILL.md`, mirrored or symlinked to `.agents/skills/` for Codex and Cursor. It tells the agent when and how to call `rails ai:query …` or the MCP tools, the section names, and "regenerate with `rails ai:bridge`".
- **Why:** With progressive loading, this costs about 100 tokens until used, compared with an always-loaded CLAUDE.md block. One file works across all three tools.
- **Distinct from what exists:** The gem already *serves* skill packs (`rails_use_skill`, `rails_resolve_skill`, `ai:skills:*`, registry). That is a remote-pack distribution system. This proposal is a static, generated skill describing *this app and this gem's interface*. A natural extension: `ai:skills:install` writes resolved packs out as SKILL.md folders.
- **Files:** `lib/generators/rails_ai_bridge/install/` (template + generator), possibly a new serializer `serializers/providers/skill_serializer.rb` so the skill body carries the compact app summary.

### 3. Claude Code plugin and hooks (Medium-high value, S–M)
- **What:** Publish a plugin (or generate a project `.claude/settings.json` snippet) with:
  - a `SessionStart` hook that runs `rails ai:bridge` only if the fingerprint changed, emitting `additionalContext` with a 10–20 line summary;
  - a `PostToolUse` hook (Edit/Write matching `db/schema.rb`, `config/routes.rb` or `app/models/**`) that regenerates in the background;
  - the `.mcp.json` entry;
  - the skill from item 2.
- **Prerequisite:** Fix B3 (`generate_context` should use the cache) first, or every hook costs a full boot plus introspection (about 1.1 s or more).
- **Files:** a new top-level `claude-plugin/` (`.claude-plugin/plugin.json`, `hooks/hooks.json`, `skills/`), plus the install generator option `--claude-hooks`. The existing `watcher.rb` (listen gem) covers the same need for non-Claude users.

### 4. MCP features not yet used (mixed value)
| Feature | Status in the gem | Value | Effort | Files |
|---|---|---|---|---|
| Tool annotations | **Used** on all tools (read_only, idempotent; provider tool marked open_world) | – | – | – |
| Streamable HTTP | **Used** (`StreamableHTTPTransport` in `server.rb` and `middleware.rb`) | – | – | – |
| `outputSchema` / structured content | Not used: tools return text only | High for CLI reuse and programmatic clients; lets an agent read JSON instead of parsing markdown | M (per tool; start with schema, routes and models) | `lib/rails_ai_bridge/tools/*.rb`, `base_tool.rb` |
| Resource subscriptions (`subscriptions/listen`, 2026-07-28) / list_changed | Not used | Medium: push "schema changed" to long-lived clients. Client support is uneven, so verify Claude Code honours it first. | M | `resources.rb`, `server.rb` (SDK 1.13 `subscription_bus:`), hooked to the `Fingerprinter` change |
| `ttlMs`/`cacheScope` on list/read (required in 2026-07-28) | Not set by the gem; check whether the SDK fills defaults | Medium, a spec-compliance item | S | `resources.rb` |
| Elicitation / `InputRequiredResult` | Not used | Low: read-only tools rarely need user input | – | – |
| OAuth 2.1 / Protected Resource Metadata | Has bearer token, resolver and JWT decoder (`mcp/authenticator`); no PRM/OAuth discovery | Low–medium: only matters for remote HTTP deployments | M | `lib/rails_ai_bridge/mcp/`, `middleware.rb` |

### 5. Token-budget-aware output (Medium value, S–M)
- **What exists:** The `detail` parameter (summary/standard/full) and the 150-line cap on context files.
- **What's missing:** an explicit budget. Add `max_tokens:` (approximated as bytes/4) to `rails_get_context`, the CLI and the serializers, ranking sections by relevance and truncating with "N more; call X".
- **Measured payloads:** 15.7 KB (standard) and 20.4 KB (full), about 4k and 5k tokens on a 6-model app. A 300-model app will be far larger, so the budget matters most there. Also report the token estimate in `doctor`.
- **Files:** `tools/get_context.rb`, `serializers/`, `doctor.rb`.

### 6. Eval harness proving the context helps (High credibility value, L)
- **What:** A small fixed question set over a realistic sample app, with known answers ("which columns does `orders` have", "what route handles X", "which callbacks run on User save"). Run each question with no context, with CLAUDE.md, with MCP and with CLI, and score exact-match answers plus token cost.
- **Why:** It is the only defensible differentiator against rails-ai-context's feature count. It also guards against regressions such as the silent "0 models" failure.
- **Files:** new `eval/` (questions YAML, runner script, answer keys), plus an optional manual CI workflow. It needs API keys, so keep it out of the default CI.

---

## Top recommendations (ordered)
1. **Fix silent partial introspection** (C1) and move the stray `_spec.rb` out of `spec/internal/app` (C2). S, and the highest correctness risk.
2. **Memoize rubydex enrichment per run** (B2) and **route `generate_context` through `ContextProvider`** (B3). Both S; they prevent quadratic slowdowns on large apps and make hooks and the watcher cheap.
3. **Currency:** Ruby floor to 3.3, make Ruby 4.0 blocking, trim CI to supported Rails versions, raise the `mcp` floor to 1.12 or higher, fix the `STATUS_ICONS` warning. S.
4. **CLI + SKILL.md + Claude Code plugin with a SessionStart hook** (D1–D3). This is the "useful beyond MCP" story; build in that order.
5. **outputSchema** on the core tools (D4), so MCP and CLI share one JSON contract.
6. Extend the perf baseline to cover the full preset, models and generation; extend mutation testing to the introspectors and caches; build the eval harness when there's time.

**Skipped or unverified:** no benchmark on a large real app (the dummy app has 6 models, so the quadratic claim comes from reading the code); mutant was not run; exact Rails 7.1/7.2 EOL dates; whether the SDK auto-fills `ttlMs`; whether newer rubydex versions exist; whether Claude Code honours resource subscriptions.
