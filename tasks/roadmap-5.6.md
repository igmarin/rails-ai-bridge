# rails-ai-bridge 5.6.0 roadmap — multi-agent execution plan

Input: `tasks/preplan-rails-ai-bridge-5-6.md` and the reports in `tasks/research/` (R1 architecture, R2 context files, R3 rails-ai-context, R4 issues, R5 currency/perf/quality).

## Owner decisions (2026-12-09)
- Ruby floor raised to **3.3** in 5.6 (gemspec and CI move together; Lane F).
- `context_layout: :agents_md` is **opt-in** in 5.6; default flips in 6.0 (Lanes D/E).
- Baseline adds a real app via `REFERENCE_APP_PATH` (aggregate numbers only; Lane B).
- Issue triage executed: #332/#333/#344 closed won't-do (#369 replaces #344), #338/#334/#340/#342 rescoped. Lane A = #367, Lane B = #368.

## Ground rules (every lane)

1. **Non-breaking.** No removed config key, public constant, output format, or user-facing rake task, and **no change to default generated output** unless Lane B numbers show it is not worse. The gem has no deprecator today (checked: only plain `warn`); Lane D adds `RailsAiBridge.deprecator = ActiveSupport::Deprecation.new('6.0', 'rails-ai-bridge')` registered as `app.deprecators[:rails_ai_bridge]`. Runtime warnings only for things a **user sets** (semantic flags, `:devin` key, `legacy_agent_files` option). Internal-only code slated for removal (`Service*`, unused Registry errors, `AssistantFormatsPreference`) gets YARD `@api private` / `@deprecated`, never a runtime warning. Every removal also gets an `UPGRADING.md` entry and a line in the 6.0 list.
2. **File ownership.** A lane edits only the files it owns. Shared files (`CHANGELOG.md`, `README.md`, `UPGRADING.md`, `docs/`) are edited only by Lane I; other lanes drop a fragment in `tasks/changelog/<lane>.md`.
3. **Gate before merge:** `bundle exec parallel_rspec`, `bundle exec rubocop`, `doc_parity_spec` (with GEMINI.md added, Lane A), plus the lane's own gate below.
4. **Gates are runnable unless marked (manual).** Manual gates are reviewed by the owner before merge.
5. **Code search:** start every task with `codegraph_explore` (index in `.codegraph/`); use `graphify query` against `graphify-out/` for cross-file questions. Both indexes are gitignored: an agent in a git worktree must run `codegraph index` there first (unverified how long that takes — measure once in Lane A), and the coordinator re-indexes the main checkout after each merge (`codegraph index`; `/graphify` update).
6. **TDD** for every behavior change; one PR per lane item group, small enough to review in 30 min.

## Dependency graph

```
Week 1:  A (hygiene) ──┬─> C (introspection)      B (baseline) parallel with A; must finish before C/E merge
                       ├─> D1 (all new config keys + deprecator, one PR) ──┬─> D2 (tools, warnings)
                       │                                                    ├─> E (context files, opt-in)
                       │                                                    └─> G (dev-process)
                       └─> F (CI/currency)
Week 2-3: E, G; then H (needs D2 + G merged: shares tools/)      I continuous, release prep end of week 3
Week 4:  buffer, RC on owner's real app, release 5.6.0
```

---

## Lane A — Hygiene (first, 1 agent, ~2-3 h) — R1 top 10 #1-4, #7; R5
Owns: `lib/tasks/` -> `rakelib/`, `rails-ai-bridge.gemspec`, `Gemfile`, `Gemfile-mutation*`, `lib/rails_ai_bridge/tasks/rails_ai_bridge.rake` (constant warning only), `spec/internal/app/helpers/`, repo-root `GEMINI.md`, `spec/**/doc_parity_spec.rb`, `Archspec.rb`.
1. Move `lib/tasks/{perf,quality,zeitwerk}.rake` to `rakelib/` (dev-only; user tasks live in `lib/rails_ai_bridge/tasks/`, checked).
2. gemspec: explicit allowlist (`lib/**`, `exe/**`, `LICENSE`, `README.md`, `CHANGELOG.md`, `UPGRADING.md`, generator templates).
3. Remove `skunk` and unused `rubocop-rails-omakase`; refresh mutation lockfile; fix `docs/COVERAGE.md` mention via fragment for Lane I.
4. Fix `STATUS_ICONS` "already initialized constant" (53 warnings).
5. Move stray `_spec.rb` out of `spec/internal/app/helpers` (breaks eager load outside RSpec).
6. Repo `GEMINI.md` -> pointer to AGENTS.md; `doc_parity_spec` asserts GEMINI.md *is* that pointer (stops the drift R1 found).
7. Before switching the gemspec to an allowlist: grep `lib/` for runtime reads outside `lib/` (skill registry source path, templates). First pass found none via `Engine.root`/`../..`; check the skill registry explicitly. Do not commit `tasks/` before this lands (current `git ls-files` gemspec would ship it).
**Gate:** `gem build` before/after, diff `gem contents` lists; install built gem into a fresh `rails new` app, run the install generator and `rails ai:bridge`, `rails ai:doctor`; `rails -T` in that app shows no `perf:`/`quality:`/`docs:` tasks.

## Lane B — Baseline + eval harness (parallel with A, 1 agent, ~1-2 days) — preplan success measure; R3/R5
Owns: new `script/eval/` (not shipped), `tasks/baseline-5.5.md`.
1. Reference apps: spec/internal + one owner-chosen real Rails app (details stay out of the repo; config via env var path).
2. Measure on **5.5.0 before any behavior change**: session-start tokens per assistant file set, line/byte size of each generated file, cold introspect / generate_context time per preset, models count (to time the suspected quadratic rubydex step).
3. Fixed question set (~20 Rails questions: schema, associations, routes, callbacks, jobs, auth) with expected answers; runner script that records answer accuracy with/without context.
**Gate:** `tasks/baseline-5.5.md` committed with numbers + commands; rerunnable with one command.
This is the instrument for the success measure. Owner sets the 5.6 thresholds from it.

## Lane C — Introspection correctness + performance (after A, 1 agent, ~1 day) — R5 #1-2
Owns: `lib/rails_ai_bridge/introspectors/model*`, `rubydex_adapter*`, `context_provider.rb`, `tool_result_cache.rb`, `fingerprinter*`, `lib/rails_ai_bridge/introspector.rb`.
1. Model introspection: rescue `ScriptError` (incl. `LoadError`) on eager load; return a `warnings:` key instead of silently reporting 0 models; surface it in doctor output via fragment to Lane G.
2. Memoize rubydex enrichment per introspection run; confirm complexity with a 200-model synthetic app.
3. `generate_context` uses the `ContextProvider` cache. Checked: that cache is in-memory only (no file I/O in `context_provider.rb`), so this helps the watcher/server process, not a fresh `rails ai:bridge`. Decide in the PR whether to persist a fingerprint to `tmp/` so a fresh-process no-change run can skip introspection.
**Gate:** new specs for the eager-load failure path; enrichment linear on 200 models (Lane B timings); no-change rerun < 10 ms **inside the watcher process**; fresh-process number reported either way.

## Lane D — Config + tools (after A, 1 agent, ~1 day) — R1 #3, #5-6; R4 #338, #342
Owns: `lib/rails_ai_bridge/configuration.rb`, `lib/rails_ai_bridge/config/`, `engine.rb` (deprecator registration), `lib/rails_ai_bridge/tools/get_config.rb`, `tools/get_conventions.rb`, `assistant_formats_preference.rb`, `service.rb`, `service_errors.rb`, `registry/` (YARD markers only). Formatter edits (#342 rendering, label de-dup on the formatter side) are handed to Lane E, which owns `serializers/`.
**D1 (first PR, unblocks E and G):** deprecator + every new config key at once: `context_layout`, `context_byte_budget`, `omit_tool_table_with_mcp`, `next_call_hints`, `excluded_tools`, MCP-config install flags.
**D2:** items below.
1. `semantic_introspector_enabled` / `semantic_context_depth`: keep setters, make them warn via the deprecator "no effect, removed in 6.0".
2. `excluded_tools` (#338 rewritten): validated list; unknown tool name raises at boot with a did-you-mean.
3. #342 cut down: render `timezone_confirmed` in `rails_get_config` (formatter half goes to Lane E). No new tag.
4. Move `ARCH_LABELS`/`PATTERN_LABELS` to one constant the tool uses (Lane E points the formatter at it); collapse the `:notable`/`:detected` gem-key fallback in tools to `:notable_gems`.
5. Runtime deprecation warnings: `:devin` format key, `legacy_agent_files` option. YARD-only `@deprecated`: `AssistantFormatsPreference`, `Service*`, `Registry::ProtocolError`/`ResponseTooLargeError`.
**Gate:** specs for each warning and for `excluded_tools` validation; a host initializer that sets every 5.5 key still boots with zero errors.

## Lane E — Context-file consolidation, opt-in (after D item 6, 1 agent, ~2-3 days) — R2, R3 ideas 1-3, 5
Owns: `lib/rails_ai_bridge/serializers/` (all, incl. config/conventions formatters handed over from D), `lib/generators/rails_ai_bridge/install/`. Starts after D1.
1. `context_layout: :agents_md`: AGENTS.md is the one full file, always written; CLAUDE.md managed region becomes `@AGENTS.md` (user text outside the region preserved — `ManagedRegion` already does this, add a regression spec); `copilot-instructions.md` keeps full body.
2. GEMINI.md stays full until `@` import support in Gemini Code Assist is verified (open item for Lane I).
3. Add `paths:` frontmatter to `.claude/rules/*` so schema/models rules load only when relevant — under `:agents_md` only. Make it default only if Lane B shows schema-question accuracy does not drop.
4. Byte budget alongside the 150-line cap; omit the MCP tool table from context files when MCP is configured (opt-in under the new layout).
5. Generator: write per-client MCP config (`.cursor/mcp.json`, `.vscode/mcp.json`, `.codex/config.toml`, `.gemini/settings.json`) behind install flags. **Merge, never overwrite**: these files hold other user settings. Fix the "Cursor auto-discovers .mcp.json" message; `minimal` profile writes AGENTS.md.
6. Bugs from R2 (Claude never sees AGENTS.md; Devin loads the summary twice): fixed by `:agents_md`; default layout only documented.
7. Formatter halves from D: render `timezone_confirmed`; point conventions formatter at D's shared label constant.
**Gate:** golden-file specs for both layouts (default layout output byte-identical to 5.5 except intended fixes); Lane B token measurement under `:agents_md` vs 5.5 baseline; a 5.5 app with hand-edited CLAUDE.md keeps the edits; an existing `.vscode/mcp.json` / `.codex/config.toml` with user keys keeps them.

## Lane F — CI + currency (after A, 1 agent, ~0.5 day) — R5 #3; R1 test health
Owns: `.github/workflows/`, `.mutant.yml`, gemspec dependency lines (coordinate with A: F starts after A merges).
1. Ruby 4.0 job becomes blocking; add Rails 8.1; drop EOL Rails jobs from CI **only if** the gemspec floor moves with them (owner decision Q1).
2. `mcp` floor: test the lowest claimed version in CI or raise it (owner decision Q1).
3. Mutant: remove `--fail-fast` from the CI invocation so the score is real; add introspectors + caches to subjects; stays advisory.
**Gate:** green matrix; CI tests the floor of every runtime dependency it claims.

## Lane G — Dev-process features (after D1, 1 agent, ~2 days) — preplan goal "improve dev process"; R3 ideas 4, 7; R4 #344 alt
Owns: `lib/rails_ai_bridge/doctor/`, `doctor.rb`, `tools/base_tool.rb`, `tools/explain_symbol*`, `introspectors/code_intelligence_introspector.rb`.
1. Doctor checks: brakeman / bundler-audit present (replaces #344), codegraph/graphify index present and fresh vs `git HEAD`, introspection warnings from Lane C.
2. `rails ai:bridge:check` (non-zero exit when context files are stale) for CI and pre-commit. New task file under `lib/rails_ai_bridge/tasks/` coordinated with Lane A.
3. "Next call" hint at the end of tool answers (short, `next_call_hints` key from D1).
4. Codegraph/graphify: `rails_explain_symbol` reports index staleness and the exact re-index command.
**Gate:** specs per doctor check; `check` task exits 1 on a stale fixture.

## Lane H — Beyond MCP (week 2-3 after D2 + G merge, 1-2 agents, ~4-5 days) — R5 Part D, R3 ideas
Owns: new `lib/rails_ai_bridge/cli/` or `tasks/query.rake`, `tools/*` output schemas (only after D2 and G merged — they touch `tools/` first), new `extras/claude-code-plugin/` (not shipped in gem).
1. `rails ai:query <section> [--json]` sharing the tool implementations; `--static` uses no-boot mode (3-5 ms vs ~930 ms boot).
2. `outputSchema` on core tools (schema, models, routes, config) = one JSON contract for MCP and CLI.
3. Claude Code plugin with SessionStart hook that runs `rails ai:bridge:check` and regenerates when stale.
4. Opt-in generated `rails-app` SKILL.md (`.agents/skills/` + `.claude/skills/`). Low priority: the competitor dropped skills after they went unused; critical guidance stays in AGENTS.md.
**Gate:** CLI JSON validated against the same schema the MCP tools declare (spec); plugin: hook script spec'd as a shell test + (manual) fresh Claude Code session on spec/internal.
If week 3 runs short, H moves to 5.7.0; nothing else depends on it.

## Lane I — Docs, issues, release (continuous, coordinator)
Owns: `CHANGELOG.md`, `README.md`, `UPGRADING.md`, `docs/` (incl. `COMPARISON.md`, `ROADMAP.md`, `GUIDE.md`), `CLAUDE.md`, `AGENTS.md`.
**Gate:** `doc_parity_spec` green; (manual) owner reads the release notes and UPGRADING before tagging.
1. Fix: COMPARISON numbers (35 tools, downloads), README Codex path (`.codex/config.toml`), SSE -> Streamable HTTP, Copilot MCP claim, shipped items in ROADMAP, GUIDE dead semantic flags, `configuration.rb` "six sub-objects" (fragment to D).
2. #340 becomes `docs/assistant-compatibility.md`: which file each assistant reads (from R2, with sources) — backs Lane E.
3. Verify Gemini Code Assist `@` import support; record result.
4. Merge changelog fragments; UPGRADING 5.6 deprecations; release checklist.

### Issue actions (proposed — not executed until the owner approves)
| Issue | Action |
|---|---|
| #340 | Retitle to compatibility matrix, Lane I |
| #342 | Remove `phase-2`; scope to Lane D item 3 |
| #338 | Rewrite to `excluded_tools`; remove `phase-3`; Lane D |
| #334 | Rewrite as decision "third confidence tag?"; propose won't-do |
| #332, #333 | Close won't-do (all facts filesystem-derived, tags add no signal) |
| #344 | Close won't-do; replacement = Lane G doctor check (new issue) |
| #265, #266 | Keep, label 6.x; #265 trimmed to Rails edges on top of codegraph/graphify |
| New | One issue per lane A-I linking this roadmap |

## 6.0 removal list (deprecated in 5.6)
`legacy_agent_files` (.cursorrules, .devinrules, .codex/README.md), `:devin` key + `.devin/rules`, always-on Cursor/Copilot rule files, `.claude/rules` (or convert to skill), `AssistantFormatsPreference`, `Service*` framework, `Registry::ProtocolError`/`ResponseTooLargeError`, semantic flags; flip `context_layout` default to `:agents_md`.

## Effort summary
A 0.5d · B 1-2d · C 1d · D 1d · E 2-3d · F 0.5d · G 2d · H 4-5d · I continuous. Total ~13-16 agent-days; with 3-4 parallel lanes and owner review, 5.6.0 RC in ~3 weeks, release week 4.
