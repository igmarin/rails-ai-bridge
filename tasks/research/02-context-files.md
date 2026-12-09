# rails-ai-bridge: are per-assistant context files still needed? (research as of 2026-12-07)

Read-only research. No repo files edited. Web claims are cited to the URL actually fetched;
"search-only" means the claim came from a search-result summary of the official site, not a page fetch.
"UNVERIFIED" means I could not confirm it from a primary source.

## 0. Verdict on the owner's belief

Partly right. Split by artifact:

| Artifact | Converged? | Detail |
|---|---|---|
| Instruction file | **Mostly yes, on AGENTS.md.** | Every tool checked reads AGENTS.md natively, with three exceptions that matter: Gemini CLI (default GEMINI.md, AGENTS.md only via `context.fileName`), Gemini Code Assist (GEMINI.md only in VS Code), and several Copilot surfaces (GitHub.com Chat, Visual Studio, JetBrains and Eclipse chat, IDE code review read only `.github/copilot-instructions.md`). Claude Code reads AGENTS.md only when there is **no** CLAUDE.md. |
| Skills (SKILL.md) | **Yes on format; nearly yes on location `.agents/skills/`.** | Every tool supports SKILL.md. All but Claude Code read `.agents/skills/`. Claude Code reads only `.claude/skills/` (its memory page states nothing under `.agents/` is read). |
| MCP config | **No.** | Root `.mcp.json` works for Claude Code and the VS Code Copilot harness. Others use their own files: `.cursor/mcp.json`, `.codex/config.toml`, `.gemini/settings.json`, `.junie/mcp/mcp.json`, `.devin/mcp_config.json`, `opencode.jsonc`. |

So "drop GEMINI.md and the other per-tool files" is wrong as stated. "Stop duplicating content into them" is right: make AGENTS.md the one full body and turn CLAUDE.md and GEMINI.md into import stubs.

Side finding (not fixed): `install_generator.rb:37` prints "Created .mcp.json (auto-discovered by Claude Code, Cursor, etc.)". Cursor/Grok Build reads `.cursor/mcp.json`, not `.mcp.json` (https://docs.grok.com/build/agents-window/mcp).

Side finding: Cursor is now **Grok Build**. `cursor.com/docs/context/rules` 308-redirects to `docs.grok.com/build/agents-window/rules`. Press reports SpaceX acquired Cursor and rebranded it (https://thenewstack.io/spacex-cursor-grok-build/, https://www.engadget.com/2237655/spacex-officially-acquired-ai-coding-startup-cursor/). The `.cursor/` paths still work. The redirect is first-hand; I only have press reports for the corporate details.

## 1. Per-tool matrix

| Tool | Instruction files read natively | Nested / path-scoped rules | Agent Skills (project path) | MCP config |
|---|---|---|---|---|
| **Claude Code** | `CLAUDE.md`, `.claude/CLAUDE.md`, `CLAUDE.local.md`. Reads `AGENTS.md` / `.claude/AGENTS.md` natively since v2.1.277, **only when no CLAUDE.md exists** in cwd or above (default setting `claude-md-or-agents-md`). An `@AGENTS.md` import in CLAUDE.md is the documented fallback. Not read: `AGENTS.override.md`, `.agents/`. | Nested CLAUDE.md load on demand. `.claude/rules/*.md` with `paths:` frontmatter load only for matching files. Rules **without** `paths` load every session. | Yes, `.claude/skills/<name>/SKILL.md`, following the agentskills.io spec. `.agents/skills` is not read. | `.mcp.json` at project root |
| | Sources: https://code.claude.com/docs/en/memory, https://code.claude.com/docs/en/skills, https://code.claude.com/docs/en/mcp | | | |
| **OpenAI Codex** | `AGENTS.override.md`, then `AGENTS.md`, then `project_doc_fallback_filenames` (config). At most one file per directory. 32 KiB combined cap (`project_doc_max_bytes`). | Concatenated root to cwd; nearer files win. No glob scoping. | Yes, `.agents/skills` from cwd up to repo root. No `.codex/skills`. | `~/.codex/config.toml`, or project `.codex/config.toml` for trusted projects (search-only: developers.openai.com/codex/mcp) |
| | Sources: https://learn.chatgpt.com/docs/agent-configuration/agents-md, https://learn.chatgpt.com/docs/build-skills (redirect targets of developers.openai.com/codex/...) | | | |
| **Gemini CLI** | **`GEMINI.md` by default.** AGENTS.md only if listed in `context.fileName` in `settings.json`. Supports `@file.md` imports. | Hierarchical: global, workspace and ancestors, plus just-in-time per directory. No glob scoping. | Yes, `.gemini/skills/` or the `.agents/skills/` alias (the alias wins). | `.gemini/settings.json` `mcpServers` (project scope is the default) |
| | Sources: https://geminicli.com/docs/cli/gemini-md/, https://geminicli.com/docs/cli/skills/, https://geminicli.com/docs/tools/mcp-server/. The skills page notes Gemini CLI was replaced by Antigravity CLI for unpaid and Google One users on 2026-06-18. | | | |
| **Antigravity (Google, IDE + CLI)** | `AGENTS.md` or `GEMINI.md`, `.agents/AGENTS.md`, `.agents/rules/*.md`. **All found rules are combined**, so a full GEMINI.md next to AGENTS.md duplicates context. | No subfolders below the workspace. `.agents/rules` supports `trigger: glob` with `globs`. Rule files without a valid trigger are silently discarded. | `.agents/skills/` (search-only) | UNVERIFIED |
| | Source: https://antigravity.google/docs/rules.md | | | |
| **Gemini Code Assist** | VS Code: **only `GEMINI.md`**. IntelliJ: `GEMINI.md` or `AGENT.md`. AGENTS.md is not mentioned. | Subdirectory GEMINI.md override parent files. | UNVERIFIED | `~/.gemini/settings.json` (VS Code) |
| | Source: https://docs.cloud.google.com/gemini/docs/codeassist/use-agentic-chat-pair-programmer. Whether it expands `@` imports is UNVERIFIED. | | | |
| **GitHub Copilot** | `.github/copilot-instructions.md` is read on **every** surface except Eclipse code review. `AGENTS.md` (nested allowed, nearest wins), root `CLAUDE.md` and root `GEMINI.md` are read by cloud agent, GitHub.com code review and Copilot CLI. VS Code Chat reads AGENTS.md but not CLAUDE.md or GEMINI.md. **GitHub.com Chat, Visual Studio chat, JetBrains chat, Eclipse chat and IDE code review do not read AGENTS.md.** | `.github/instructions/*.instructions.md` with `applyTo`: supported in VS Code, Visual Studio, JetBrains, Xcode, cloud agent and code review. | Yes: `.github/skills`, `.claude/skills`, `.agents/skills`. | VS Code Copilot harness: `.mcp.json` at workspace root, `mcpServers` format. `.vscode/mcp.json` belongs to the deprecated Local harness. Cloud agent: repo settings. |
| | Sources: https://docs.github.com/en/copilot/reference/custom-instructions-support, https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions, https://code.visualstudio.com/docs/agents/reference/agent-skills-reference, https://code.visualstudio.com/docs/agents/reference/mcp-configuration. Whether cloud agent and CLI concatenate several of these files is UNVERIFIED. | | | |
| **Cursor → Grok Build** | Agents Window: `.cursor/rules/*.mdc` (plain `.md` there is ignored) and `AGENTS.md` (root and nested). Terminal UI: `.grok/rules/*.md`, plus `.cursor/rules/*.md` and `.claude/rules/*.md` "for compatibility". `.cursorrules` is not mentioned. | `.mdc` `globs` for path scope (Agents Window only; the TUI loads all rules in full). Nested AGENTS.md supported. | Yes: `.agents/skills/` and `.cursor/skills/`, with `.claude/skills/` and `.codex/skills/` for compatibility. | `.cursor/mcp.json` (not `.mcp.json`) |
| | Sources: https://docs.grok.com/build/agents-window/rules, https://docs.grok.com/build/agents-window/skills, https://docs.grok.com/build/agents-window/mcp | | | |
| **Windsurf → Devin Desktop / Devin CLI** | `AGENTS.md`, `AGENTS.local.md`, `AGENT.md` always-on. Devin CLI also reads **`CLAUDE.md`** as always-on. Legacy `.windsurfrules` and `.windsurf/rules/*.md` are still imported. `.devin/rules/*.md` is the native location. | Nested AGENTS.md per directory. `.devin/rules` supports `trigger` frontmatter, including globs. **The default for a rule file with no `trigger` is not documented.** | Yes: `.devin/skills/`, plus `.agents/skills/` and legacy `.windsurf/skills/`. | Devin CLI: `.devin/mcp_config.json` (search-only). Desktop: `~/.codeium/windsurf/mcp_config.json` (search-only). |
| | Sources: https://docs.devin.ai/desktop/cascade/agents-md, https://docs.devin.ai/desktop/cascade/skills, https://docs.devin.ai/cli/extensibility/rules | | | |
| **JetBrains Junie** | In order: `.junie/AGENTS.md` (exclusive if present); else root `AGENTS.md` plus `.junie/playbook.md` and `.junie/rules/*.md`; else legacy `.junie/guidelines.md`. CLAUDE.md is not read; on first open Junie offers to import other agents' files. | Nested and path-scoped rules not documented. | `.junie/skills/` plus `.agents/skills/` (search-only) | `.junie/mcp/mcp.json` (search-only) |
| | Source: https://junie.jetbrains.com/docs/guidelines-and-memory.html. **JetBrains AI Assistant chat, as distinct from Junie, is UNVERIFIED.** | | | |
| **OpenCode** | `AGENTS.md` (global, then workspace upward, then nested on demand). Falls back to `CLAUDE.md` in any directory without AGENTS.md. The `instructions` config takes globs. | Nested on demand. No frontmatter globs. | `.opencode/skills`, `.claude/skills`, `.agents/skills` | `opencode.jsonc` `mcp.servers`. Whether it reads `.mcp.json` is UNVERIFIED. |
| | Sources: https://opencode.ai/docs/rules/, https://opencode.ai/docs/skills/, https://opencode.ai/docs/mcp-servers/ | | | |
| **Zed (built-in agent)** | **First match only**, in order: `.rules`, `.cursorrules`, `.windsurfrules`, `.clinerules`, `.github/copilot-instructions.md`, `AGENT.md`, `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`. **A committed `.cursorrules` or `.github/copilot-instructions.md` wins over AGENTS.md.** | Nested: UNVERIFIED (not stated). | Has a Skills feature; project path UNVERIFIED. | `context_servers` in settings (UNVERIFIED) |
| | Source: https://zed.dev/docs/ai/instructions | | | |
| **Amp** | `AGENTS.md` (cwd and parents up to $HOME, plus subtree files when it reads files there). Falls back to `AGENT.md` or `CLAUDE.md`. | Files @-mentioned from AGENTS.md can carry `globs:`/`paths:` frontmatter and load only when matching files are touched. | `.agents/skills/` and `.claude/skills/` (search-only, ampcode.com/manual/agent-skills.md) | UNVERIFIED |
| | Source: https://ampcode.com/docs/customize/agents-md | | | |
| **Kiro** | `.kiro/steering/*.md` plus `AGENTS.md` (root, `~/.kiro/steering/`, subdirectories). AGENTS.md is always included. | Steering `inclusion: fileMatch` with `fileMatchPattern` globs. | `.kiro/skills/`, plus `.agents/skills/` on Kiro CLI 3.7.1 or later | `.kiro/settings/mcp.json`: UNVERIFIED |
| | Sources: https://kiro.dev/docs/steering/, https://kiro.dev/docs/skills/ | | | |

AGENTS.md is stewarded by the Agentic AI Foundation (Linux Foundation). agents.md lists 23 adopters, including Codex, Jules, Cursor, Devin, Windsurf, Junie, Gemini CLI, Copilot coding agent, VS Code, Zed, Amp, opencode and Kiro-adjacent tools (https://agents.md/). Agent Skills: https://agentskills.io/ (open standard, originally from Anthropic).

## 2. What the gem writes today

Default when `config/rails_ai_bridge/install.yml` is absent: `format: :all`, `split_rules: true`, which covers all keys in `ContextFileSerializer::FORMAT_MAP`. Install profiles (`profile_resolver.rb`):
- `minimal` = `claude cursor devin copilot gemini` with no split rules. **It does not include `codex`, so it writes no AGENTS.md.**
- `full` = all formats.
- `custom` = interactive prompts.
- `mcp` = only `.mcp.json`.

| # | Output path | Class | Default | lib LOC (exclusive) | spec LOC |
|---|---|---|---|---|---|
| 1 | `CLAUDE.md` | `Providers::ClaudeSerializer` (+ Claude header/footer formatters in `:full` mode) | on | 29 + 40 | 218 |
| 2 | `AGENTS.md` | `Providers::CodexSerializer` (+ codex header/footer) | on | 119 + 38 | 139 |
| 3 | `GEMINI.md` | `Providers::GeminiSerializer` (+ gemini header/footer) | on | 29 + 51 | ~10 (refs in shared specs) |
| 4 | `.github/copilot-instructions.md` | `Providers::CopilotSerializer` (+ header/footer) | on | 153 + 35 | 145 |
| 5 | `.ai-context.json` | `JsonSerializer` | on | 32 | (in context_file_serializer_spec) |
| 6 | `.claude/rules/rails-{context,schema,models,mcp-tools}.md` | `ClaudeRulesSerializer` | on (split) | 294 | 274 |
| 7 | `.cursor/rules/rails-{engineering,project,models,controllers,mcp-tools}.mdc` | `CursorRulesSerializer` | on (split) | 318 | 247 |
| 8 | `.devin/rules/rails-{context,mcp-tools}.md` | `DevinRulesSerializer` (+ `DevinSerializer` for the body) | on (split) | 77 + 128 | 53 + 155 |
| 9 | `.github/instructions/rails-{models,controllers,mcp-tools}.instructions.md` | `CopilotInstructionsSerializer` | on (split) | 143 | 60 |
| 10 | `.cursorrules` | `RulesSerializer` → `RulesOrchestrator` → `RulesDocumentBuilder` + 5 `Rules*Builder`s + rules header/footer | **off** (`legacy_agent_files`; slated for removal in 6.0) | 38+26+66+40+49+92+103+110+30 = **554** | 56+192+46+33+48+48+54+55 = **532** |
| 11 | `.devinrules` | `DevinSerializer` | off (legacy) | (shared with #8) | (shared) |
| 12 | `.codex/README.md` | `CodexSupportSerializer` | off (legacy) | 67 | 39 |
| 13 | `.mcp.json` | install generator only | on at install | n/a | n/a |
| — | legacy gate | `LegacyAgentFiles` + `config.output.legacy_agent_files` | — | 60 + config | spread across output_spec, context_file_serializer_spec |

Shared code that stays regardless: `BaseProviderSerializer` (310), `StackOverviewBuilder`, `ModelLineFormatter`, `LineEnforcer`, `McpGuideFormatter` / `McpToolReferenceFormatter`, `SharedAssistantGuidance`, `RuleFileWriter`, `ContextSummary`, the section formatters, `ManagedRegion`.

Facts from the code that drive the recommendations:
- **CLAUDE.md and GEMINI.md are byte-identical in `:compact` mode.** Both call `BaseProviderSerializer#render_compact` with the same header ("# App — AI Context"); only the `:full` header and footer differ.
- **`.claude/rules/*.md` and `.devin/rules/*.md` have no frontmatter.**
  - The Claude rules (including `rails-schema.md`) therefore load **every session**, on top of CLAUDE.md. That costs always-on context and gives no path scoping.
  - Devin's default for a rule file without `trigger` is undocumented, so the Devin rules may be inert, or they may duplicate AGENTS.md.
- **`.devin/rules/rails-context.md` is `DevinSerializer` output.** That serializer was written for the 6K-character `.devinrules` cap, which the gem itself now calls deprecated.
- **The MCP tool cheat sheet appears in 5 places:** the compact McpGuide section plus `rails-mcp-tools.*` under claude, cursor, devin and copilot.
- **Today Claude never sees the gem's AGENTS.md**, because the gem also writes CLAUDE.md. Devin CLI reads **both** CLAUDE.md and AGENTS.md as always-on, so Devin gets the app summary twice.
- **Maintenance cost is visible in this repo.** Its own `GEMINI.md` has drifted from `CLAUDE.md`: it says `:full` runs 27 introspectors where CLAUDE.md says 28, and its serializer list is out of date.

## 3. Recommendations per format

Precondition for the stubs: **always write AGENTS.md whenever `claude` or `gemini` is selected.** Otherwise a stub points at a missing file. Today that happens with the `minimal` profile and with custom `install.yml` lists that omit `codex`. Merge the `claude_max_lines` and `codex_compact_model_list_limit` budgets into one AGENTS.md budget, and keep it under Codex's 32 KiB combined cap.

| Format | Recommendation | Reason | Migration impact |
|---|---|---|---|
| `AGENTS.md` | **KEEP as the canonical full body.** Render it with the current compact renderer; rename the "codex" concept to "agents". Always generated. | Read natively by Codex, Cursor/Grok, Devin, Junie, OpenCode, Amp, Kiro, Zed, Antigravity, Copilot (VS Code, cloud agent, CLI), and Claude Code when no CLAUDE.md exists. | Not breaking. Keep the `:codex` key as an alias of `:agents`. Content changes slightly if model-list limits merge. |
| `CLAUDE.md` | **REPLACE WITH an `@AGENTS.md` import stub.** Write it into a managed region; put any Claude-only notes below. | Claude reads AGENTS.md only when no CLAUDE.md exists, and many repos have a hand-written CLAUDE.md. The import is the documented path, works on pre-2.1.277 versions and in sessions where AGENTS.md support is off, and never loads the file twice. A symlink breaks on Windows clones and blocks Claude's Edit tool. Also fixes Devin's double load. | Not breaking: the `:claude` key and file survive. Changelog note: "CLAUDE.md now imports AGENTS.md". Users who parse CLAUDE.md content (rare) are affected. |
| `GEMINI.md` | **REPLACE WITH a `@./AGENTS.md` import stub.** Optionally also emit `.gemini/settings.json` with `context.fileName: ["AGENTS.md","GEMINI.md"]`, but that file also holds user MCP config, so it needs a merge; I would skip it. | Gemini CLI defaults to GEMINI.md and supports `@file` imports. Gemini Code Assist in VS Code reads only GEMINI.md. Antigravity combines every rule file, so today a full GEMINI.md next to AGENTS.md doubles the context. **Dropping the file outright would leave Gemini CLI and Code Assist users with nothing.** UNVERIFIED: whether Code Assist expands `@` imports; if not, those users get a one-line file. | Not breaking: key kept, content shrinks. Code Assist risk goes in the changelog. |
| `.github/copilot-instructions.md` | **KEEP with a full body**, rendered by the same renderer as AGENTS.md (drop the Copilot-specific `CopilotSerializer` divergence). | It is the only file read by GitHub.com Chat, Visual Studio, JetBrains and Eclipse chat, and IDE code review. Zed picks it over AGENTS.md (first match), so it cannot be a stub. | Not breaking. Content converges on the AGENTS.md body. `copilot_compact_model_list_limit` becomes redundant: deprecate it. |
| `.github/instructions/*.instructions.md` | **KEEP the models and controllers files** (they really are path-scoped with `applyTo`). **Drop `rails-mcp-tools.instructions.md`** (`applyTo: "**/*"` duplicates the main file). | Path scoping is the one thing AGENTS.md cannot express. | Minor. The stale mcp-tools file stays in users' repos; UPGRADING should tell them to delete it. |
| `.cursor/rules/*.mdc` | **KEEP only the glob-scoped `rails-models.mdc` and `rails-controllers.mdc`.** **Drop the alwaysApply files** `rails-project.mdc`, `rails-mcp-tools.mdc` and probably `rails-engineering.mdc`, or move engineering rules into AGENTS.md. | Cursor/Grok reads AGENTS.md, so alwaysApply files duplicate it. Glob-scoped rules are what is worth keeping. Watch the Grok Build rebrand: `.cursor/` still works today. | Minor. Delete note for 3 files. |
| `.claude/rules/*.md` | **CONVERT or DROP.** Either add `paths:` frontmatter (models → `app/models/**`, schema → `db/**`) and drop `rails-context.md` and `rails-mcp-tools.md`, or drop the folder in favour of the skill below. My preference: drop and move schema and models into skill `references/`, because `rails_get_schema` already serves that on demand. | Without `paths`, these files are always-on duplicates of CLAUDE.md content. Grok Build's TUI also reads `.claude/rules`, the only argument for keeping a scoped version. | Breaking for anyone relying on them. Needs an UPGRADING note listing 4 files to delete. |
| `.devin/rules/*.md` | **DROP** (deprecate in 5.x, remove in 6.0, with the legacy set). | Devin reads AGENTS.md (and CLAUDE.md) natively. `rails-context.md` is the 6K-capped legacy body, and the no-`trigger` behavior is undocumented. | `:devin` key removal is breaking: `bridge_for[devin]` and `watcher_formats` raise errors. **Silent trap:** an `install.yml` containing only removed keys filters to empty, which returns `nil`, which means "generate all". Fix by warning on unknown keys. Delete note for 2 files. |
| `.cursorrules`, `.devinrules`, `.codex/README.md` | **DROP in 6.0 as already announced.** | No tool needs them. Stale committed copies are harmful: **Zed picks `.cursorrules` before AGENTS.md**, and Devin still imports `.windsurfrules`-style legacy files. | Breaking only for the opt-in flag (already in UPGRADING). The 6.0 note should tell users to `git rm` old copies. |
| `.ai-context.json` | **KEEP** (out of scope). | Machine-readable output, not tied to any tool. | — |
| `.mcp.json` | **KEEP. Fix the install message.** Optional later: offer `.cursor/mcp.json`, `.gemini/settings.json` and `.codex/config.toml` snippets in `rails ai:help` rather than writing them. | Root `.mcp.json` works for Claude Code and the VS Code Copilot harness only. | Message fix only. |

## 4. Agent Skills as a new output

**Recommendation: yes, add one opt-in `rails-app` skill.** Write it to `.agents/skills/rails-app/` and to `.claude/skills/rails-app/`.
- `.agents/skills/` covers Codex, Gemini CLI, Antigravity, Cursor/Grok, Devin, Junie, OpenCode, Amp, Kiro CLI and Copilot.
- `.claude/skills/` is needed only for Claude Code.
- Write the second directory as a real copy, not a symlink, for Windows.

- Frontmatter: spec fields only (`name`, `description`, optionally `license`, `compatibility`, `metadata`, `allowed-tools`). Claude-only extensions are ignored elsewhere.
- Body: the procedures the always-on file should not carry. Examples:
  - "before adding a column, call `rails_get_schema(table:)`"
  - "to change a model, `rails_get_model_details` first"
  - the test and lint commands
  - when to use each MCP tool
- `references/`: the current schema, models and controllers digests and the MCP tool cheat sheet. This **replaces** the 4–5 duplicated `rails-mcp-tools.*` and `rails-schema/models.*` rule files with one progressively disclosed copy.
- Keep the anti-hallucination guardrails and the stack summary in AGENTS.md. A skill loads only when the model matches its description, so it is unreliable for rules that must always apply.
- Strongest objection: the MCP tools already describe themselves, and a skill that just restates tool docs adds tokens with no new behavior. Add it only if it carries real procedure, not a tool list.
- Overlap: the gem already has a skill-pack registry (`rails ai:skills:*`, `rails_resolve_skill` tool). Decide whether the generated skill is a static file or a registry pack; don't ship both concepts unexplained.
- UNVERIFIED: how Copilot, OpenCode and Amp dedupe the same skill name found in both `.agents/skills` and `.claude/skills`. Amp is documented as first-match; Gemini prefers `.agents`.

**Are rules folders still worth it?** Only where they are glob-scoped: Cursor `globs`, Copilot `applyTo`, and optionally Claude `paths`. Always-on rule files duplicate AGENTS.md in every tool that reads both. Reference material belongs in skills or MCP, not in rules.

## 5. Deletion estimate

Tier 1, already announced for 6.0 (legacy files):
- lib: about **680 LOC**. Rules* stack 554, `CodexSupportSerializer` 67, `LegacyAgentFiles` 60, plus config and docs lines.
- spec: about **570–620 LOC**. Rules* specs 532, codex_support 39, plus legacy cases in output, context_file_serializer and rake specs.

Tier 2, this proposal:
- Drop Devin: `DevinSerializer` 128 + `DevinRulesSerializer` 77 = **205 lib**, about **210 spec**.
- Gemini and Claude become stubs: delete `GeminiSerializer` and its header/footer, and the Claude header/footer if `:full` mode also goes through AGENTS.md. About **80–120 lib**, a few dozen spec lines rewritten. **Dropping Gemini alone saves under 100 lines; it is not the payoff.**
- Collapse `CodexSerializer` and `CopilotSerializer` into one renderer: about **150–200 lib**, about **150 spec**.
- `.claude/rules` dropped (or reduced to 2 path-scoped files): **~200–294 lib**, **~200–274 spec**.
- Cursor trimmed to 2 glob rules: **~150 lib**, **~120 spec**.
- New code: skill emitter, about 80–120 lib plus specs; stub writer, about 30 lib.

Net:
- lib: about **1,300–1,600 LOC deleted** out of ~3,260 in `serializers/providers` + `formatters/providers` (roughly 40–50%), minus about 150 added.
- spec: about **1,200–1,500 LOC deleted** out of ~6,600 serializer spec lines.
- Also: 2 format keys gone (`devin`, and `gemini`/`claude` reduced to stub writers), 3 config knobs (`legacy_agent_files`, `copilot_compact_model_list_limit`, the `claude_max_lines`/`codex` limit merge), and fewer install prompts.

## 6. Suggested rollout

1. **5.x (non-breaking):**
   - AGENTS.md always written when claude or gemini is selected.
   - CLAUDE.md and GEMINI.md become import stubs.
   - Add `paths` frontmatter, or deprecation warnings, to `.claude/rules`.
   - Deprecate `:devin`.
   - Warn on unknown `install.yml` keys.
   - Fix the `.mcp.json` message.
   - Add the opt-in skill.
2. **6.0 (breaking):**
   - Remove the legacy trio and `:devin`.
   - Collapse serializers.
   - Trim the cursor and copilot split rules to the glob-scoped ones.
   - UPGRADING lists every generated path to `git rm`: `.cursorrules`, `.devinrules`, `.codex/README.md`, `.devin/rules/rails-*.md`, `.claude/rules/rails-*.md`, `.cursor/rules/rails-{project,mcp-tools,engineering}.mdc`, `.github/instructions/rails-mcp-tools.instructions.md`.

## 7. Unverified / open

- JetBrains AI Assistant (non-Junie) instruction files.
- Whether Zed reads nested files; Zed skills path.
- MCP config files for Amp, Kiro and Zed; whether OpenCode reads `.mcp.json`.
- Whether Gemini Code Assist expands `@` imports.
- Devin default for `.devin/rules` files with no `trigger`.
- Whether Copilot cloud agent and CLI concatenate copilot-instructions.md + AGENTS.md + CLAUDE.md + GEMINI.md, which would mean duplicates when all are full.
- Cursor → Grok Build: the docs redirect was observed directly; the acquisition details come only from press.
- Codex and Devin MCP paths came from search summaries of official docs, not direct fetches.
