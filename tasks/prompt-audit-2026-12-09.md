# Prompt audit — Claude Code configuration for rails-ai-bridge (2026-12-09)

## Assumptions
- **Project root:** `/Users/igmarin/Developer/Personal/rails-ai-bridge`. Git history is available (git 2.54, `.git` owned, no symlinks/commondir/alternates/includes).
- **Target model:** Claude Opus 5.5, the model running this session, for every file. No file pins its own model.
- **Scope:** the Claude Code configuration only, as requested.
  - Project: `CLAUDE.md`, `AGENTS.md`, `examples/demo_app/CLAUDE.md`, `examples/demo_app/AGENTS.md`. There is no `.claude/` directory and no `CLAUDE.local.md`.
  - Ancestors: `/Users/igmarin/AGENTS.md`, a symlink to `~/.agents/AGENTS.md`. It has the same text as `~/.claude/CLAUDE.md`, so it was audited once.
  - User level: `~/.claude/CLAUDE.md` (a symlink to `~/.agents/AGENTS.md`) and 84 skills under `~/.claude/skills/` (80 of them symlinks into `~/.agents/skills/`). There are no `rules/`, `commands/`, `agents/` or `output-styles/` folders. **Any edit at user level affects all projects.**
  - Plugins: 936 skill/command/agent files under `~/.claude/plugins/`. These are reported only; no edits are proposed for them.
- **Depth:** project files and `~/.claude/CLAUDE.md` were read in full. The 84 user skills and the plugin files were scanned with signal searches (pressure-word density, dated idioms, retired model IDs), and only the top hits were read. A skill with no hits has not been read line by line.
- **Unread import:** `AGENTS.md:85` imports `@LEAN-CTX.md`, which does not exist (finding 1).
- **Absolute paths not checked:** `~/xerj-data/admin.key` and `localhost:9200` in `~/.claude/CLAUDE.md:20`.
- .env files, credential files, private keys, and a coding agent's settings and MCP files are outside this audit, so a prompt or model ID kept in one may not have been checked.

## Summary
The three findings that matter most:
1. **The gem's own generated context, as shown in `examples/demo_app/CLAUDE.md`, contradicts itself.** It lists `minitest` as the test gem but tells the assistant to run `bundle exec rspec` (lines 100 and 110). The demo app has no `spec/` or `test/` directory. The same file uses the shouting register (`**Always start with…**`, "Silent guesses are forbidden", "Strictly follow"), which Opus 5.5 over-applies. This text comes from `lib/rails_ai_bridge/serializers/`, so every user of the gem gets it. It is the product's prompt surface and needs its own audit (see Next step).
2. **`AGENTS.md` and `CLAUDE.md` have drifted apart.** They disagree on the per-tool rule folders (`AGENTS.md:39` says `.codex/`, `CLAUDE.md:46` says `.claude/rules/`). `AGENTS.md` also carries sections Claude never sees, and one of them imports a file that doesn't exist.
3. **Three user-level skills look tuned to an eval grader:** `load-context`, `optimize-performance` and `security-check`. They use "fails the audit", the `answer.md` artifact name, and blocks of caps-lock MUST/NEVER. These load in every project.

Counts: Group 1 = 4, Group 2 = 6, Group 3 = 0, Group 4 = not applicable (no request-building code in scope).

This audit did not run your code or prompts, so it has not measured what any change does on your project. Test each change before you rely on it.

## Findings (highest confidence first)

| # | Location | Evidence | Pattern | Why obsolete | Conf. | Action |
|---|---|---|---|---|---|---|
| 1 | `AGENTS.md:81-86` | `Full rules: @LEAN-CTX.md` | G2 Volatile specifics | `LEAN-CTX.md` does not exist in the repo, so the import resolves to nothing | High | rewrite (diff A) |
| 2 | `AGENTS.md:39` vs `CLAUDE.md:46` | `` `.codex/` `` vs `` `.claude/rules/` `` | G2 Contradiction | The code has `claude_rules_serializer.rb`. `.codex/` is only the legacy `codex_support` README that is due for removal in 6.0. The repo contradicts `AGENTS.md` | High | rewrite (diff B) |
| 3 | `examples/demo_app/CLAUDE.md:100,110` (same in `AGENTS.md`) | `bundle exec rspec — run tests` with `testing: minitest` | G2 Contradiction (inside the file) | The generated file disagrees with its own gem list. The commands are hard-coded in the template | High | flag: fix the template in `lib/rails_ai_bridge/serializers/` (outside this audit's scope), then regenerate |
| 4 | `examples/demo_app/CLAUDE.md:1,4,91` | `rails-ai-bridge: v5.2.0`; `rails_explain_symbol … (requires .codegraph/)` | G2 Volatile specifics | The gem is now v5.5.0, has 22 tools, and has a Graphify fallback. The committed example is stale | High | rewrite = regenerate with `rails ai:bridge` (no hand diff; the file is generated) |
| 5 | `examples/demo_app/CLAUDE.md:17,51,106,107,44` | "Silent guesses are forbidden"; "**Always start with `detail:"summary"`**"; "Strictly follow"; "Always use the database schema"; "always consider database performance" | G1a Boosters | Opus 5.5 follows instructions closely, so stacked emphasis causes over-triggering and rigid behaviour. Sources: `anti_hallucination_rules.rb`, `shared_assistant_guidance.rb`, `base_provider_serializer.rb`, `copilot_serializer.rb`, `mcp_guide_formatter.rb` | Medium | flag (the source is outside this audit's scope) |
| 6 | `examples/demo_app/CLAUDE.md:45` | "when using gems like `ransack` or `pg_search`" | G1c Kitchen-sink | The demo app uses neither gem. Generic template text gets applied where it doesn't fit | Medium | flag (template) |
| 7 | `CLAUDE.md` (whole file) vs `AGENTS.md` | Same architecture text in two copies; `AGENTS.md` adds a Multi-Issue Workflow, lean-ctx and Code intelligence sections | G2 Duplicated info drifting apart | Claude Code reads `CLAUDE.md` and skips `AGENTS.md` when both exist, so the two copies have diverged (finding 2) | Medium | rewrite (diff C, proposed only) |
| 8 | `~/.claude/skills/optimize-performance/SKILL.md:29-41` *(all projects)* | "Reordering for narrative flow fails the audit even when the underlying work was correct."; "output MUST follow this seven-step report order" | G1c Grader vocabulary; G1a Boosters | The text describes the grader, not the requirement, and its caps-lock gates over-apply on Opus 5.5 | Medium | rewrite (diff D) |
| 9 | `~/.claude/skills/load-context/SKILL.md:66` *(all projects)* | "your output `answer.md` MUST follow the template below exactly. You MUST replicate the template block in its entirety" | G1c Grader vocabulary; G1a | `answer.md` is an eval artifact name, and "replicate in its entirety" freezes the output shape of one eval | Medium | rewrite (diff E) |
| 10 | `~/.claude/skills/security-check/SKILL.md:50` *(all projects)* | "you MUST run search and directory listing tools…" | G1a Boosters | The requirement is real (read the code first), but the register is shouting. Line 20 ("NEVER reproduce credentials") is a safety rule and stays | Medium | rewrite (diff F) |
| 11 | `~/.claude/skills/load-context/SKILL.md:43` vs `~/.claude/CLAUDE.md:19-21` *(all projects)* | "ALWAYS run and cite the exact `grep -r` commands" vs "Code search tools (try these before grepping)" | G2 Contradiction | One file mandates grep and the other says to try codegraph/xerj first. The fix adds or drops a command, so it isn't applied | High | flag: you decide which order wins |
| 12 | `AGENTS.md:95` | "Rust workspaces also pass `--cargo`"; `--backend deepseek` | G1c Padding / Volatile | The Rust line is copied from another repo's template and doesn't apply to this gem. The flags belong to an installed tool and were not checked | Low | flag |
| 13 | `~/.claude/skills/graphify/SKILL.md` (824 lines) *(all projects)* | — | G2 Verbose SKILL.md | It can't be read in one sitting and loads whole on every trigger | Low | flag |

**`~/.claude/CLAUDE.md`:** no findings. Every path it names was checked except the two absolute ones listed above.

### Plugins (report only; no edits proposed)
- The `superpowers` SessionStart text uses "EXTREMELY-IMPORTANT", "ABSOLUTELY MUST" and "even a 1% chance… you ABSOLUTELY MUST invoke the skill". This is G1a pressure language that Opus 5.5 over-applies: it invokes skills on trivial turns.
- `omc` (`oh-my-claudecode` 5.8.3): `skills/plan/SKILL.md` has 26 caps markers and `agents/critic.md` has 21. Each appears twice, under `marketplaces/` and under `cache/`.
- `egm`: `skills/egm-bootstrap/SKILL.md` has 17 caps markers.

When a booster is removed and reasoning then looks shallow, raise `effort` instead of adding the emphasis back.

## Proposed diff (nothing applied)

**A — AGENTS.md: drop the dead import (finding 1)**
```diff
 <!-- lean-ctx -->
 ## lean-ctx

 Prefer lean-ctx MCP tools over native equivalents for token savings.
-Full rules: @LEAN-CTX.md
 <!-- /lean-ctx -->
```
(Whether lean-ctx is still configured couldn't be checked, because `.mcp.json` is out of scope. If it isn't, delete the whole block.)

**B — AGENTS.md: match the code (finding 2)**
```diff
-13. **Per-tool split rules** — `.codex/`, `.cursor/rules/`, `.devin/rules/`, `.github/instructions/`
+13. **Per-tool split rules** — `.claude/rules/`, `.cursor/rules/`, `.devin/rules/`, `.github/instructions/`
```

**C — CLAUDE.md: one source of truth (finding 7; proposed only — confirm before applying)**
Move `CLAUDE.md`'s fuller Testing paragraph (per-worker dummy apps under `tmp/`, shared `spec/internal`) into `AGENTS.md`, then replace the body of `CLAUDE.md` with:
```markdown
@AGENTS.md
```
This matches the roadmap direction (Lane E) and the repo's own GEMINI.md fix (Lane A item 6).

**D — optimize-performance/SKILL.md:29-41**
```diff
-NEVER optimize without a baseline measurement
-ALWAYS write a regression spec before optimizing (query count assertion)
-ALWAYS verify with EXPLAIN ANALYZE for database changes
-
-NEVER write the report as "I applied includes(:author), then wrote a spec
-to lock it in." The spec MUST be written and shown failing BEFORE the fix
-appears in your output. Reordering for narrative flow fails the audit even
-when the underlying work was correct.
+Take a baseline measurement before optimizing.
+Write a regression spec (query-count assertion) and show it failing before the fix; the report presents the work in that order.
+Verify database changes with EXPLAIN ANALYZE.
@@
-When completing a performance optimization, output MUST follow this seven-step report order. Each step must appear in output:
+Report a completed optimization in this order:
```

**E — load-context/SKILL.md:66**
```diff
-When asked to load project context (or write a plan/recommendation involving context), your output `answer.md` MUST follow the template below exactly. You MUST replicate the template block in its entirety, including the **Resources** section and all three reference links at the end. To avoid ceremony and keep the output concise, weave the motivating principle directly into the introduction rather than using a separate header:
+When loading project context, or writing a plan that depends on it, use the template below, including the Resources section. Put the motivating principle in the introduction rather than under its own header.
```

**F — security-check/SKILL.md:50**
```diff
-Before writing any findings or analysis, you MUST run search and directory listing tools to find source files in the workspace (e.g. controllers, models, config files). Perform a code-level security review on the actual files found. Only if the workspace is completely empty may you return a checklist and state that no source files were provided.
+Before writing findings, find the source files in the workspace (controllers, models, config) and review those files. Return a checklist only when the workspace has no source files, and say so.
```

## Next step
`/claude-api prompt-audit lib/rails_ai_bridge/serializers lib/generators`: the text the gem generates for every user (findings 3, 5 and 6) is the most valuable prompt surface in this repo, and it was outside this audit's scope. It fits the roadmap as part of Lane E.
