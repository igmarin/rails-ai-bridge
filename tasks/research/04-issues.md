# Open issue triage: rails-ai-bridge (2026-12-07, read-only)

Repo state: `main` at 990261e (PR #361 merged today). Last release 5.5.0 (2026-11-20). No open PRs.
Recent closed context: v5.4.0 hardening (#343, #347-#350), metrics (#339), Prism tag series (#315-#320, #326), #345 closed as dup of #266, #337 closed as already-shipped.

## Table

| # | Summary | State in code | Relevant late 2026? | Rec | Effort | Depends on / relates to |
|---|---------|---------------|---------------------|-----|--------|-------------------------|
| 340 | Document/verify that OpenCode and VS Code/Copilot read files the gem already writes (AGENTS.md, `.github/copilot-instructions.md`, `.github/instructions/*.instructions.md`) | Outputs exist: `lib/rails_ai_bridge/serializers/context_file_serializer.rb` (codex -> `AGENTS.md`, copilot, gemini -> `GEMINI.md`); `serializers/providers/copilot_instructions_serializer.rb` writes `.github/instructions/rails-{models,controllers,mcp-tools}.instructions.md` with `applyTo` front matter (matches VS Code's format). No OpenCode mention anywhere in lib/docs except `docs/COMPARISON.md:28` (competitor column). `docs/ROADMAP.md:68` still says "OpenCode + VS Code serializer targets" (stale, contradicts the issue's corrected scope). | Yes, and more so: this doc is the evidence base for consolidating on AGENTS.md. If AGENTS.md covers Codex, Cursor, OpenCode, Copilot (and maybe Gemini via config), that justifies dropping per-tool files. | DO NOW, widen scope to "AGENTS.md compatibility matrix" (which assistants read AGENTS.md natively, which need a setting, which still need their own file) | S | Precondition for any decision to drop GEMINI.md / per-tool files. Fix ROADMAP line 68 in the same PR. |
| 342 | Render the already-collected `timezone_confirmed` fact in tool output and assistant files | `ConfigIntrospector` returns `timezone` + `timezone_confirmed` (`lib/rails_ai_bridge/introspectors/config_introspector.rb:44-45`, spec `config_introspector_spec.rb:34,40`, GUIDE.md:495). Rendering ignores `timezone_confirmed`: `tools/get_config.rb:36`, `serializers/formatters/sections/config_formatter.rb:22`. `rails_get_context` (`tools/get_context/`) does not render timezone or the config section at all. `:config` is `BOOT_REQUIRED` (`static_app.rb:25-28`), so the offline case is simply "section absent". | Yes but low value; small. | DO NOW, cut scope: show "(confirmed at runtime)" / "(unconfirmed)" in `rails_get_config` and the config section of generated files; adding timezone to `rails_get_context` is optional (agents can call `rails_get_config`). Drop the confidence-tag part unless #334 lands. | S | Its "confidence markers" criterion overlaps #334; resolve #334 first or use plain text. |
| 333 | Confidence tags for job facts | No jobs MCP tool exists. Jobs render only in generated files via `serializers/formatters/sections/jobs_formatter.rb`. `job_introspector.rb` has no `provenance`. Owner comment (2026-10-24) asks whether scope is generated files or a new tool; unanswered. Note: closed #319's title claims "controller, job, and view tools", but jobs were skipped. | Weak. Tags in compact generated files (<=150 lines) cost lines; if output consolidates on AGENTS.md, that budget is tighter. | CLOSE as won't-do (or fold into #332 as one "provenance coverage" ticket if owner wants it) | S-M | Grouped with #332 by triage note. |
| 332 | Confidence tags for `rails_get_test_info` | No provenance in `introspectors/test_introspector.rb` (152 lines) or `tools/get_test_info.rb`. `ProvenanceLines` exists (`tools/provenance_lines.rb`, used by `get_controllers.rb`, `get_view/full_formatter.rb`). All test facts are filesystem/Gemfile detection, so every fact would render `[INFERRED]`. | Doubtful: a footer that always says `[INFERRED] filesystem (N)` gives the agent no new information. | CLOSE as won't-do, or LATER bundled with #333 | S | #333 |
| 334 | Emit `[STATIC]` tag for facts read without booting | Reserved, never emitted: GUIDE.md:344, `docs/design/prism-confidence-tags.md:99,220`. `ConfidenceTag` has only VERIFIED/INFERRED (`tools/confidence_tag.rb`). Static-capable sections: schema, gems, tests, migrations, conventions (`static_app.rb:22`). Issue itself says "define provenance vs confidence first". | Weak. Tag mixes source and confidence; a third value is mostly the same as `[INFERRED]` for agents. | REWRITE scope to a one-page decision ("do we need a 3rd tag?"); likely outcome CLOSE won't-do and remove the reserved row from GUIDE | S (decision) / M (impl) | Blocks the tag part of #342; informs per-edge provenance in #265. |
| 338 | Named MCP tool presets (`:api_audit`, `:frontend`) | Nothing. Only lever today is `enable_data_tools` (`server.rb` `builtin_tools`: `TOOLS - DATA_TOOLS`) plus additive `additional_tools` (`config/server.rb:32`). Triage note: don't repurpose `additional_tools`. | Moderately: tool count (22) matters for small clients, and many clients now let users toggle tools themselves. | REWRITE scope: a validated `excluded_tools` (or `enabled_tools`) list; skip named presets until someone asks | S (denylist) / M (presets) | none |
| 266 | Implement multi-project support from accepted design | Design accepted: `docs/design/multi-project-support.md` (235 lines, has open questions section). No code (`switch_project`, project registry: zero hits in lib/spec). #345 already merged into this. | Questionable. MCP clients already run one server per workspace via `.mcp.json`; child-process isolation + version managers is a large, security-heavy surface. Competitor rails-mcp-server has it. | LATER (v6.0), and re-confirm a real user need before splitting into child issues | L | none; touches cache, endpoint policy, credentials |
| 265 | Dependency graph introspector + `rails_get_dependency_graph` | Design accepted: `docs/design/dependency-graph.md` (213 lines). No code. Partial overlap shipped in 5.5.0: `rails_explain_symbol` falls back to CodeGraph/Graphify indexes; `:code_intelligence` introspector. | Partly. Generic code graphs now come from codegraph/graphify; the unique value is Rails edges (associations, controller->model/view/job, callbacks). | LATER (v6.0), REWRITE scope to Rails-semantic edges only; lean on codegraph/graphify for generic references | L (M if trimmed) | Per-edge provenance follows whatever #334 decides. |
| 344 | Design optional host-app security audit integration | Nothing in lib. No brakeman/bundler-audit integration (only mentions in `docs/COVERAGE.md`, `docs/v5/context-providers-design.md`). Issue is design-only, deferred. | Low. Brakeman/bundler-audit/gitleaks already do this; a "map" gem running a scanner widens attack and false-positive surface. | CLOSE as won't-do. Optional tiny alternative: a Doctor check that reports whether brakeman/bundler-audit are in the Gemfile | S (alt) | none |

## Duplicates / overlaps

- #345 -> #266: already closed as duplicate. No other true duplicates.
- #332 + #333: same work stream (ProvenanceLines on more tools); triage already groups them.
- #334 overlaps #342's "confidence markers distinguish runtime from static" criterion.
- #340 duplicates the stale ROADMAP backlog line "OpenCode + VS Code serializer targets".

## Stale labels / metadata

- #342 `phase-2`: phase 2 (v5.2, milestone of #253-#263) is fully closed. Stale; it is unscheduled follow-up.
- #338 `phase-3` and #334 `phase-3`: phase 3 = v6.0 design-doc epics (#264-#266). Neither is in ROADMAP Phase 3; both are in "Backlog (unscheduled)". Label overstates commitment.
- #333 has `question` but not `todo` (inconsistent with #332); `question` is accurate while the owner's 2026-10-24 question is unanswered.
- `todo` on #344 is stale: body says "Deferred feature".
- #265/#266 titles say "v6.0"; no milestone/date evidence work is starting.
- Closed #319 title says jobs were tagged; they were not (see #333). Cosmetic.

## ROADMAP / docs staleness found (not issues, but relevant)

`docs/ROADMAP.md`:
- Line 53 header "#264 shipped in 5.3.0; #265 and #266 are next" (still true but 5.4/5.5 shipped since).
- Backlog line 64 "`search_code` trace mode": closed in #337 as already shipped.
- Backlog line 67 "AS::Notifications per tool call": shipped (#339, `lib/rails_ai_bridge/instrumentation.rb`).
- Backlog line 68 "OpenCode + VS Code serializer targets": rescoped to docs by #340.

## Suggested order

1. #340 (S): AGENTS.md compatibility matrix; fix ROADMAP backlog. Unblocks the "drop per-tool files" decision.
2. #342 (S): render `timezone_confirmed` as plain text.
3. Decide #334 (S): likely won't-do; then close #332/#333 with it, or bundle as one ticket.
4. #338 rewritten as `excluded_tools` (S) if anyone asks for fewer tools.
5. #265 / #266: hold for v6.0; re-validate need first.
6. Close #344.

## Not verified

- I did not fetch the OpenCode or VS Code docs; claims about which files they read come from the issue body (#340), which cites https://opencode.ai/docs/rules/ and https://code.visualstudio.com/docs/agent-customization/custom-instructions.
- Whether Gemini CLI can read AGENTS.md (via its context file name setting) is unverified; check before dropping GEMINI.md.
- No specs were run; state is from grep and file reads.
