# rails-ai-context vs rails-ai-bridge: competitor study (2026-12-07)

Scope: read-only research. No repo files edited. Nothing below proposes copying their code or wording; ideas are described as approaches to build in our own design.

Sources checked live today (via `gh api`, rubygems API):
- Repo: https://github.com/crisnahine/rails-ai-context (verified: correct repo, MIT, 192 stars, 12 forks, 0 open issues, created 2026-03-18, last push 2026-12-06)
- RubyGems: https://rubygems.org/gems/rails-ai-context (v5.39.2, published 2026-12-06, 86,960 total downloads, 200 on current version)
- README: https://github.com/crisnahine/rails-ai-context/blob/main/README.md
- CHANGELOG: https://github.com/crisnahine/rails-ai-context/blob/main/CHANGELOG.md (13,143 lines)
- SECURITY: https://github.com/crisnahine/rails-ai-context/blob/main/docs/SECURITY.md
- ADRs: https://github.com/crisnahine/rails-ai-context/tree/main/docs/adr (0001-0014, 0013 missing)
- Plugin: https://github.com/crisnahine/rails-ai-context/tree/main/plugins/rails-ai-context
- Ours: rails-ai-bridge 5.5.0 (2026-11-20), 13,133 total downloads, 18 stars.

"Verified" = read in a primary source today. "Unverified" = inferred or not checked.

---

## 0. Their state in one paragraph

v5.39.2, 137 GitHub releases in 2026 (Mar 53, Apr 25, May 2, Jun 2, Jul 7, Aug 13, Sep 7, Oct 27, Nov 0, Dec 1). That is near-daily patch releases in bursts, with a quiet November. Ruby 3.1+, Rails 7.0 to 8.1 (railties `>= 7.0, < 9.0`), Linux/macOS/Windows, CI of 17 Ruby/Rails pairs. Runtime deps: mcp `>= 0.13, < 2.0`, prism, concurrent-ruby, thor, zeitwerk, railties. 35 read-only tools (down from 45 in v5.32.0), 40 introspectors (`:standard` 17, `:full` 40), three transports (stdio, HTTP mounted in app, CLI with no server), a static "no boot" tier, a Claude Code plugin marketplace, and one consolidated root context file (`AGENTS.md`). All verified from README and CHANGELOG.

---

## 1. Feature matrix

| Area | rails-ai-context 5.39.2 | rails-ai-bridge 5.5.0 | Status / source |
|---|---|---|---|
| Version / cadence | 5.39.2; 137 releases in 2026 | 5.5.0; minor releases ~monthly (5.3.0 Oct 8, 5.4.0 Oct 23, 5.5.0 Nov 20) | verified: `gh release list`; our CHANGELOG |
| Ruby / Rails | Ruby 3.1+, Rails 7.0-8.1 (`< 9`) | Ruby 3.2+, Rails 7.1 to `< 10` | verified: their gemspec deps via rubygems API, README; our README |
| Adoption | 192 stars, 86,960 downloads | 18 stars, 13,133 downloads | verified |
| MCP tools | 35 (`rails_` prefix over MCP; short names in CLI) | 22 (20 default + 2 data tools opt-in) | verified: README "The tools"; our `lib/rails_ai_bridge/tools/` |
| Tool names (theirs) | search_code, get_edit_context, analyze_feature, get_context, onboard, get_schema, get_model_details, get_callbacks, get_concern, get_controllers, get_routes, get_view, get_stimulus, get_partial_interface, get_turbo_map, get_test_info, generate_test, validate, security_scan, performance_check, get_config (11 sections), get_helper_methods, get_service_pattern, get_job_pattern, get_component_catalog, get_mailers, dependency_graph, migration_advisor, search_docs, query, read_logs, diagnose, review_changes, runtime_info, session_context | get_schema, get_model_details, get_context, get_routes, get_controllers, get_config, get_test_info, get_gems, get_conventions, search_code, get_view, search_semantic, query, read_logs, explain_symbol, get_stimulus, list_registry, resolve_skill, use_skill, use_agent, list_context_providers, get_provider_context | verified |
| Tool consolidation | v5.32.0 folded 10 config tools into `rails_get_config(section:)`; tools/list shrank ~11.9k to ~10.3k tokens (ADR-0010) | `get_gems`, `get_conventions`, `get_config` are separate | verified: CHANGELOG 5.32.0 |
| Introspectors | 40 (`:standard` 17 / `:full` 40); each declares a static/live/other "kind" | 28 (`:standard` 9 / `:full` 28) + opt-in `database_stats`, `semantic` | verified: README "How it works"; our CLAUDE.md |
| Parsing | Prism AST, one walk per file with listeners, content-keyed AST cache | Reflection + regex; opt-in Prism for strong params (5.3.0); rubydex for semantic search | verified |
| Confidence tags | `[VERIFIED]` / `[INFERRED]` / `[STATIC]` / `[UNAVAILABLE]`, tier line on every answer | `[VERIFIED]` / `[INFERRED]`, verification footer | verified |
| Works without boot | Full static tier: 32 of 40 introspectors answer; `--no-boot` flag; boot failure falls back automatically | Static `schema.rb` parse; no general no-boot tier | verified (their README; our README "Works Without a Database") |
| Trace / call graph | `search_code match_type=trace` (definition, callers by file and kind, route, tests); `dependency_graph` | `rails_explain_symbol` delegates to local CodeGraph/Graphify index; no built-in trace | verified |
| Write-time checks | `validate` (syntax + Rails semantics, Brakeman), `review_changes`, `generate_test`, `migration_advisor`, `security_scan`, `performance_check` | none | verified |
| Next-call hints | Most answers end with `_Next: rails_...(...)_` | none (unverified, not seen) | verified theirs |
| Read-only SQL | `query`: SELECT/WITH/SHOW/EXPLAIN/DESCRIBE, read-only txn, timeout, row cap, secret-column refusal incl. PostgreSQL plan check; off in production | `rails_query`: opt-in, SELECT-only, read-only txn on PG, 100-row cap, 5s timeout, redaction | verified |
| HTTP auth | None. SECURITY.md: "No HTTP entry point authenticates a client". 403 outside dev/test unless `allow_http_in_production` | Bearer token / resolver / JWT decoder, `require_http_auth`, rate limiter, CORS config | verified: their docs/SECURITY.md "MCP HTTP transport"; our README |
| Outbound federation | none | `rails_get_provider_context` with SSRF allowlist | verified (absent from their README/tool list) |
| Skill/agent registry | Explicitly rejected skills: ADR-0011 says a rules skill "went unused in a real session" | `rails_list_registry`, `resolve_skill`, `use_skill`, `use_agent`, skill packs | verified: ADR-0011 line 29 |
| Root context file | Single `AGENTS.md`; `CLAUDE.md` holds only `@AGENTS.md` (unless Claude is the only tool); full copy in `.github/copilot-instructions.md`; measured 13.4k to 5k session-start tokens on a 149-model app | Separate `CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, Copilot file, each rendered per assistant | verified: CHANGELOG 5.38.2 |
| Scoped rules | Only when root files are off; each rule file declares one scope (always / paths / on request) written per tool (`paths:`, `globs:`, `alwaysApply`, `applyTo`) | `.claude/rules/`, `.cursor/rules/`, `.devin/rules/`, `.github/instructions/` always | verified |
| Context size budget | Bytes: root 12 KB compact / 24 KB full, rule file 8 KB, 240-char list lines with `...N more`. Cites Codex 32 KiB project-doc cap | Lines: ~150-line compact files | verified theirs; Codex 32 KiB figure is their claim (unverified by me) |
| Tool table in context files | Removed in MCP mode ("an MCP client lists its tools itself"); kept only in CLI mode | We embed a tool reference with params (`McpToolReferenceFormatter` in Copilot output, `McpGuideFormatter` tables in compact files) | verified both |
| Anti-hallucination rules | Six rules, on by default, no all-caps (they cite Claude Code docs that caps make Claude over-apply) | Own rules, default on (5.2 epic) | verified theirs; our caps usage: grep found no MUST/NEVER/ALWAYS in `anti_hallucination_rules/` |
| Assistant targets (files) | Claude Code, Cursor, Copilot, OpenCode, Codex CLI. Windsurf dropped in 3.0.0 (2026-03-26); `.cursorrules` dropped in 5.38.2. Gemini never supported (0 changelog hits) | Claude, Codex, Cursor, Devin, Copilot, Gemini, JSON | verified |
| MCP config per client | Writes `.mcp.json`, `.cursor/mcp.json`, `.vscode/mcp.json` + `.github/mcp.json`, `opencode.json`, `.codex/config.toml`; `mcp-entry` prints config for Claude Desktop, Windsurf, Zed, JetBrains | Only `.mcp.json`; docs say Codex via `.codex/mcp_servers.json`, Copilot "Not supported natively" | verified theirs (README); ours from README/GUIDE grep |
| Claude Code plugin | Repo is a plugin marketplace; plugin adds MCP server + `SessionStart` hook (matcher `startup|clear|compact`) that injects the rules; one server serves every app in a monorepo folder (ADR-0012) | none | verified: `plugins/rails-ai-context/hooks/hooks.json` |
| Git hooks | Optional pre-commit hook that runs `validate` on staged Ruby/ERB/JS | none | verified (CHANGELOG 5.3x entries) |
| CLI | Standalone binary `rails-ai-context` (init, serve, tool NAME, context, doctor, watch, preset, uninstall, mcp-entry, version); `bin/rails ai:*` equivalents; finds app from subdirs; `--app-path`, `--environment`, `--no-boot` | Rake only: `ai:bridge[:target]`, `ai:serve`, `ai:serve_http`, `ai:doctor`, `ai:watch`, `ai:inspect`, `ai:skills:*` | verified |
| Standalone install | `gem install` + `init`, no Gemfile entry; YAML config | Gemfile only | verified |
| Non-interactive install | Every install question has a flag (`--tools`, `--mcp`, `--cli`, `--mcp-only`, `--prune`, `--defaults`) (ADR-0007) | Interactive generator; profile resolver | verified theirs; ours partially (unverified whether all prompts have flags) |
| Uninstall | `uninstall` removes only what it wrote, keeps user lines | none found (`grep -i uninstall lib` empty) | verified |
| Copy-paste prompts | `docs/PROMPTS.md`: install/upgrade/fix/remove prompts an agent runs itself | none | verified |
| Multi-tool presets | `preset architecture|debugging|migration` | backlog | verified |
| Resource templates | 5 templates + 9 static resources | `rails://models/{name}`, `rails://views/{path}`, `rails://stimulus/{name}` | verified |
| Observability | `rails_ai_context.tools.call` AS::Notifications | `rails_ai_bridge.tool.call` with success/error_class (5.4.0) | verified |
| Custom tools + test helper | `custom_tools` + `RailsAiContext::TestHelper` (`execute_tool`, `assert_tool_response_includes`) | `additional_tools`; test helper unverified | verified theirs |
| Diff-aware regeneration | "Re-running keeps what you have, adds what is missing"; byte-skip of unchanged files not stated | SHA256 fingerprints skip unchanged files | ours verified; theirs unverified |
| Caching | Introspection cached by file fingerprint; content-keyed AST cache; tool response cut at `max_tool_response_chars` (200k) | Fingerprinter, bounded ToolResultCache (1,000 entries), cache warmer | verified |
| Doctor | Readiness score, checks install files, MCP configs, plugin state, Claude Code settings/policies | Readiness score 0-100 | verified |
| Eval / effectiveness check | Issue #622 "repeatable check whether context files stay effective" closed COMPLETED 2026-10-29, but no runner found in the public tree (only `scripts/site.rb`) | none | unverified (shipped status) |
| Recorded docs site | Website rebuilt per commit from real tool answers against `site/sample_app` | YARD docs | verified |
| Issue-report line | Every answer ends with ~40-token line asking the agent to offer a GitHub issue (off via config) | none | verified |
| Update check | Standalone binary checks rubygems once a day (opt-out env var, off in CI) | none | verified |

---

## 2. Ideas worth adopting (ranked by user value / effort)

### 1. One root file: AGENTS.md as source, CLAUDE.md as a one-line import. Effort S/M
- What they do: render root content once into `AGENTS.md`; `CLAUDE.md` contains `@AGENTS.md`; Copilot gets a byte-identical copy. They measured session-start load dropping from ~13.4k to ~5k tokens on a 149-model app (their number).
- Why it matters: Cursor and Copilot in VS Code load several of these files at once. Today we render CLAUDE.md, AGENTS.md and GEMINI.md separately, so an assistant that reads two of them pays twice and may see two slightly different versions. Late-2026 Codex/Cursor/OpenCode/Devin all read AGENTS.md.
- Fit: `lib/rails_ai_bridge/serializers/providers/claude_serializer.rb`, `codex_serializer.rb`, `gemini_serializer.rb`, `context_file_serializer.rb`, `serializers/managed_region.rb` (keep user lines outside the managed block), plus a config switch in `configuration.rb` (output sub-config) so teams that want tailored per-tool files keep them. GEMINI.md could also become an import or be dropped in favour of Gemini CLI reading AGENTS.md (unverified: check Gemini CLI's `context.fileName` behaviour before deciding).
- Objection: per-assistant tailoring is one of our stated design decisions (#7). Keep it for scoped rules; consolidate only the root.

### 2. Write each client's MCP config, and fix our docs on it. Effort S/M
- What they do: install writes `.mcp.json`, `.cursor/mcp.json`, `.vscode/mcp.json`, `.github/mcp.json`, `opencode.json`, `.codex/config.toml`; `mcp-entry` prints a full-path entry for clients they do not write (Claude Desktop, Windsurf, Zed, JetBrains).
- Why: "server never shows up" is the top setup failure. Our README says Copilot MCP is "Not supported natively" and GUIDE points Codex at `.codex/mcp_servers.json`; both look wrong for late 2026 (Copilot in VS Code reads `.vscode/mcp.json`; Codex reads TOML `config.toml`). Verify against Codex and VS Code docs before changing.
- Fit: `lib/generators/rails_ai_bridge/install/install_generator.rb`, `profile_resolver.rb`; a small config-writer class under `lib/rails_ai_bridge/` (Zeitwerk); `rails_ai_bridge.rake` task `ai:mcp_entry`; README "Connect your AI client" table; `docs/GUIDE.md` line ~1436; doctor check in `lib/rails_ai_bridge/doctor/`.

### 3. Byte budgets next to the line cap. Effort S
- What: hard byte caps per file (root and rule files), truncated lists end with "...N more, see rails_get_X".
- Why: line caps let long lines blow up token cost; Codex caps project docs (they cite 32 KiB, unverified by me).
- Fit: the existing `LineEnforcer` collaborator and `serializers/providers/collaborators/`; `configuration.rb` output settings.

### 4. "Next call" hints at the end of tool answers. Effort S
- What: most answers end with a one-line suggested follow-up call.
- Why: steers the agent to drill down with the right tool instead of reading files. Cheap tokens, real behaviour change.
- Fit: `lib/rails_ai_bridge/tools/base_tool.rb` (one hook, e.g. `next_hint`), override in `get_schema.rb`, `get_model_details.rb`, `get_routes.rb`, `get_controllers.rb`.

### 5. Drop the tool table from MCP-mode context files. Effort S
- What: they stopped listing tools/params in context files when MCP is configured, since the client lists tools itself.
- Why: our `McpToolReferenceFormatter` and `McpGuideFormatter` duplicate `tools/list` in every session. Replace with a short task-to-tool map (question -> tool), which is what changes behaviour.
- Fit: `serializers/providers/mcp_tool_reference_formatter.rb`, `serializers/formatters/providers/mcp_guide_formatter.rb`, `copilot_serializer.rb`, `rules_document_builder.rb`.

### 6. Copy-paste agent prompts (install / fix / uninstall). Effort S
- What: `docs/PROMPTS.md` with prompts the user pastes into Claude Code/Codex; the agent installs, verifies and reports the one manual step left.
- Why: matches how people actually install things in late 2026. Needs flags for every generator question (idea 9) to work unattended.
- Fit: new `docs/PROMPTS.md`, README "Start here".

### 7. Claude Code plugin with a SessionStart hook. Effort M
- What: repo doubles as a plugin marketplace; plugin registers the MCP server and a `SessionStart` hook (startup/clear/compact) that prints the rules, so they survive `/clear` and compaction without committed files.
- Why: teams that do not want generated files in the repo still get the server and rules; re-injection after compaction is something static CLAUDE.md does not guarantee.
- Fit: new `.claude-plugin/marketplace.json`, `plugins/rails-ai-bridge/{.claude-plugin/plugin.json,.mcp.json,hooks/hooks.json,scripts/}`; rules text from `serializers/anti_hallucination_rules.rb`; doctor awareness in `lib/rails_ai_bridge/doctor/`. Exclude from gemspec files or ship deliberately.
- Objection: their CHANGELOG shows many follow-up fixes (double servers, Windows, monorepos, policy files). Budget for that.

### 8. `search_code` trace mode. Effort M
- What: one call returns definition, callers grouped by file and kind (model/controller/service), the route a controller caller serves, and tests that reference it.
- Why: the most common agent question before editing ("who calls this?"). Already in our backlog. We have `rails_explain_symbol`, but it needs a CodeGraph/Graphify index the user may not have.
- Fit: `lib/rails_ai_bridge/tools/search_code.rb` + `tools/search_code/` (add `match_type: trace`), reuse route data from the routes introspector; rubydex adapter (`rubydex_adapter.rb`) for definitions when available.

### 9. Flags for every install question + `uninstall`. Effort M
- What: non-interactive install (`--tools`, `--defaults`, `--prune`), and an uninstall that removes only managed regions/files.
- Why: agents and CI run installs; uninstall builds trust for trying the gem.
- Fit: `install_generator.rb`, `command_help.rb`, `profile_resolver.rb`; new `ai:uninstall` in `tasks/rails_ai_bridge.rake` using `serializers/managed_region.rb` markers.

### 10. Fold small config tools into sections. Effort S/M
- What: `get_config(section:)` instead of separate tools.
- Why: smaller `tools/list` (every session pays for it). Candidates: `rails_get_gems`, `rails_get_conventions` into `rails_get_config`; registry tools (`list_registry`, `resolve_skill`, `use_skill`, `use_agent`) into one or two tools.
- Fit: `tools/get_config.rb`, `get_gems.rb`, `get_conventions.rb`, `server.rb` registration, `ToolResultCache` keys; keep old names as aliases one major version.
- Objection: breaking change for hosts that whitelist tool names; do it in 6.0.

### 11. Write-time check tool (`validate`-like). Effort M/L
- What: check a file the agent just wrote for syntax and Rails facts (unknown column, missing route helper, callback method).
- Why: catches hallucinations after the edit, not only before. It stays read-only (reads files, returns findings).
- Fit: new `tools/validate_file.rb`; Prism (already optional dep) + schema/route introspector data.

### 12. General no-boot tier with `[STATIC]` / `[UNAVAILABLE]` and a tier line. Effort L
- What: every introspector declares whether it needs a boot; on boot failure tools answer from source and say what they could not read.
- Why: apps with missing env vars/services are common in agent sandboxes and CI. Backlog item already.
- Fit: `introspector.rb` (`BUILTIN_INTROSPECTORS` gains a kind), `static_app.rb`, `boot_manager.rb`, `tools/confidence_tag.rb`.

### 13. Standalone CLI binary. Effort M/L
- What: `exe/rails-ai-bridge` with `tool NAME`, `serve`, `doctor`, finds app root from subdirs.
- Why: lets agents without MCP (or with a server not yet approved) call tools from the shell. Lower value for our Gemfile-first audience.
- Fit: new `exe/`, gemspec `executables`, thor or OptionParser.

### 14. Effectiveness eval (A/B context files on fixed agent tasks). Effort M
- What (their stated plan, issue #622): run a fixed task set on Claude Code headless with current vs candidate context files; report session-start tokens, total tokens, tool calls, wrong names. Shipped status unverified.
- Why: the only honest way to prove our compact files and rules change behaviour. It also tells us whether our skill tools ever get called.
- Fit: `spec/` or `script/` harness against `examples/` sample app; not shipped in the gem.

Not recommended:
- The per-answer "offer a GitHub issue" line (~40 tokens each call, benefits the maintainer, not the user).
- Daily rubygems update check (network call; conflicts with our read-only/offline story in `docs/offline-mode.md`).
- Matching their 35-tool breadth for its own sake; each tool costs `tools/list` tokens in every session.

---

## 3. Keep and market / carry or drop

Things we do better (verified):
- HTTP authentication: bearer token, resolver, JWT decoder, `require_http_auth`, rate limiter, CORS. Theirs has none and refuses outside dev/test. This makes us the option for a shared dev/staging MCP endpoint.
- Outbound provider federation with SSRF allowlist and credential redaction. They have nothing comparable.
- Skill/agent registry and skill packs. Real differentiator. Strongest objection: their ADR-0011 found a rules skill went unused in a real session, so anything critical (rules, safety guidance) must live in always-loaded files, not in `rails_use_skill`.
- Devin and Gemini output targets (they never had Gemini; dropped Windsurf).
- Rails `< 10` cap vs their `< 9`.
- SHA256 diff-aware regeneration that skips unchanged files (their equivalent is not stated).
- `rails_explain_symbol` bridging to CodeGraph/Graphify indexes; rubydex semantic search.
- Smaller tool surface (22) if we market it as cheaper `tools/list`; measure and publish the token number like they did.

Things they abandoned that we still carry (verified on their side):
- Separate per-tool root files with duplicated content (they consolidated to AGENTS.md in 5.38.2). We still render CLAUDE.md, AGENTS.md, GEMINI.md separately.
- Tool tables in context files when MCP is configured (removed in 5.38.2). We embed them.
- Rule files written alongside a root file that already says the same thing (they write overview/tool rules only when root files are off). We always write split rules.
- `.cursorrules`: both dropped (we deprecated in 5.4.0, removal in 6.0).
- Many single-purpose config tools (they folded 10 into `get_config` sections). We keep `get_gems`, `get_conventions` separate.
- Windsurf (they dropped in 3.0.0); we never had it, so no action.

---

## 4. Is docs/COMPARISON.md now inaccurate? Yes. Fixes:

1. Tool count: "45 read-only tools" -> 35 (v5.32.0 folded 10 into `rails_get_config` sections, ADR-0010). Also in the "What each project is optimizing for" paragraph and the Summary ("Most tool surface: rails-ai-context (45 tools)").
2. Generated files row: say AGENTS.md is the single root, `CLAUDE.md` imports it, Copilot gets a copy, `.cursorrules` gone, scoped rules only when root files are off; plus MCP config for Claude Code, Cursor, VS Code/Copilot, OpenCode, Codex and `mcp-entry` for others. Gemini: not supported.
3. "Diff-aware regeneration: Regenerates files" is unsupported; say "re-runs keep user content and add missing parts; skip-unchanged not documented".
4. Multi-project: their ✗ is now wrong. The plugin serves every app in a monorepo/session folder (ADR-0012) and `--app-path` targets another app. Mark partial.
5. Add rows: Claude Code plugin + SessionStart hook; pre-commit validate hook; standalone CLI / no-Gemfile install; uninstall; HTTP auth (them: none, blocked outside dev/test; us: token/JWT); skill registry (them: rejected, ADR-0011).
6. Downloads: 82,463 -> 86,960 (2026-12-07). Add stars (192 vs 18) if we show adoption. Update "last verified" date.
7. "Where this table marks rails-ai-bridge with ✗ ... no CLI mode" stays true.
8. Same staleness elsewhere: README "How it compares" ("45 tools") and `docs/ROADMAP.md` competitor row ("v5.26.0, 45 tools, ~82.5k downloads") -> v5.39.2, 35 tools, ~87k.
9. Our own docs, verify then fix: README "Connect your AI client" says Copilot MCP "Not supported natively" (VS Code Copilot reads `.vscode/mcp.json`); README and GUIDE (line ~1436) say Codex uses `.codex/mcp_servers.json` (Codex uses TOML `config.toml`, as their gem writes). README also tells users to pick transport type `SSE` while our server uses Streamable HTTP (`server.rb` `STREAMABLE_HTTP_TRANSPORT`); check which label clients expect.

---

## Unverified items
- Gemini CLI reading AGENTS.md (or importing) by default; affects whether GEMINI.md can become an import.
- Cursor reading both CLAUDE.md and AGENTS.md (their claim in 5.38.2).
- Codex 32 KiB project-doc cap (their claim).
- Whether their re-run skips unchanged files byte-for-byte.
- Whether the #622 eval harness shipped (issue closed COMPLETED, no runner in public tree).
- Whether all our install-generator prompts already have flags.
