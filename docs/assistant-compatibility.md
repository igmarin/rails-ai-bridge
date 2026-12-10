# Assistant compatibility

Which instruction files each AI assistant reads by itself, whether those files can import other
files, where its MCP config lives, and which files rails-ai-bridge writes for it.

Third-party facts on this page were checked against each vendor's documentation on **2026-12-09**
(see [Sources](#sources)). Assistants change often; if a row is wrong, open an issue with a link.

## Support levels

- **Supported:** rails-ai-bridge writes a file for the assistant and tests it. Claude Code
  (`CLAUDE.md`, `.claude/rules/`), ChatGPT/Codex (`AGENTS.md`), Gemini (`GEMINI.md`), GitHub Copilot
  (`.github/copilot-instructions.md`, `.github/instructions/`) and Cursor / Grok Build
  (`.cursor/rules/*.mdc`, `AGENTS.md`).
- **Works through `AGENTS.md`, not supported:** any other assistant that reads the standard
  `AGENTS.md`, such as OpenCode and Devin. They get the same summary, but are not tested as
  assistants. The deprecated `:devin` format still writes `.devin/rules/` (plain `rails ai:bridge`
  included) and keeps its specs until 6.0 removes it.

## What each assistant reads

| Assistant | Instruction files it reads natively | `@file` imports in those files | Project MCP config |
|---|---|---|---|
| **Claude Code** | `CLAUDE.md` or `.claude/CLAUDE.md`, `CLAUDE.local.md`, `.claude/rules/**/*.md`. `AGENTS.md` only when no `CLAUDE.md` exists (Claude Code v2.1.277+) [1] | Yes: `@path/to/file`, up to four hops [1] | `.mcp.json` at the project root, key `mcpServers`. Transports: stdio, HTTP (`type: "http"`); SSE is deprecated [2] |
| **Cursor / Grok Build** (Cursor's docs now redirect to xAI's Grok Build) | `.cursor/rules/*.mdc` (a plain `.md` there is ignored) and `AGENTS.md` in the root and subdirectories. The Grok Build terminal UI reads `AGENTS.md` and `*.md` (not `.mdc`) in `.grok/rules/`, `.cursor/rules/` and `.claude/rules/`; `rails ai:bridge:cursor` writes only `.mdc` rules, so terminal users need `AGENTS.md` (`rails ai:bridge` or `rails ai:bridge:codex`) [3] | Partly: a rule can mention `@file`; the agent reads it with its tools when needed, the content is not inlined [3] | `.cursor/mcp.json` (global `~/.cursor/mcp.json`), key `mcpServers`. Transports: stdio, SSE, Streamable HTTP [4] |
| **OpenAI Codex** | `AGENTS.override.md` or `AGENTS.md` in each directory from the project root down, plus names in `project_doc_fallback_filenames` [5] | Not documented [5] | `~/.codex/config.toml`, or `.codex/config.toml` in trusted projects; `[mcp_servers.<name>]` tables. Transports: stdio, Streamable HTTP (`url`) [6][7] |
| **GitHub Copilot in VS Code** | `.github/copilot-instructions.md` or `AGENTS.md`, plus `.github/instructions/*.instructions.md` scoped with `applyTo` [8] | Markdown links only; the docs say a link does not guarantee the content reaches the model [8] | Workspace-root `.mcp.json`, key `mcpServers`. `.vscode/mcp.json` (key `servers`) belongs to the Local harness, deprecated and removed in February 2027. Transports: stdio, `http` (Streamable HTTP), `sse` (legacy) [9] |
| **GitHub Copilot cloud (coding) agent** | `.github/copilot-instructions.md`, `.github/instructions/**/*.instructions.md`, and `AGENTS.md`, `CLAUDE.md` or `GEMINI.md` [10] | Not documented | Not a repo file: JSON (`mcpServers`) in the repository settings on GitHub.com. Types `local`/`stdio`, `http`, `sse`; tools only, no OAuth remote servers [11] |
| **Gemini CLI** | `GEMINI.md`; other names (for example `AGENTS.md`) through the `context.fileName` setting [12] | Yes: `@./file.md`, relative or absolute, default depth 5 [12][13] | `.gemini/settings.json` (or `~/.gemini/settings.json`), key `mcpServers`. Transports: stdio (`command`), SSE (`url`), Streamable HTTP (`httpUrl`) [14] |
| **Gemini Code Assist** | VS Code: `GEMINI.md`. IntelliJ: "`GEMINI.md` or `AGENT.md`" (singular, as written) [15] | Not documented [15] | VS Code: `~/.gemini/settings.json` (`mcpServers`). IntelliJ: an `mcp.json` file [15] |

### Works through `AGENTS.md` (not supported)

Listed for reference; the gem does not test these.

| Assistant | Instruction files it reads natively | `@file` imports in those files | Project MCP config |
|---|---|---|---|
| **Devin (web app)** | Knowledge is pulled from `.rules`, `.mdc`, `.cursorrules`, `.windsurf`, `CLAUDE.md`, `AGENTS.md`. Knowledge is deprecated and moving to Skills [16] | Not documented | Not a repo file: Customize → MCPs in the web app. Transports: stdio, SSE, HTTP (Streamable HTTP recommended) [17] |
| **Devin CLI** | `AGENTS.md` (also `AGENT.md`, `.windsurfrules`, `CLAUDE.md`) and `.devin/rules/*.md` [18] | Not documented [18] | `.devin/mcp_config.json` (personal: `.devin/mcp_config.local.json`, global: `~/.config/devin/mcp_config.json`), key `mcpServers`. URL servers default to Streamable HTTP [19] |
| **OpenCode** | `AGENTS.md`; `CLAUDE.md` in a directory without `AGENTS.md`; extra files through the `instructions` array [20] | Not documented (use `instructions`) [20] | `opencode.json` or `opencode.jsonc` in the project (or in `.opencode/`), servers under `mcp.servers`. Local servers use stdio, remote servers Streamable HTTP. `.mcp.json` is not mentioned [21] |

### Gemini `@` imports

- **Gemini CLI: supported.** `GEMINI.md` can import other files with `@file.md`; relative and
  absolute paths work, circular imports are detected, and the default depth is 5 [12][13]. The docs
  do not say whether imports are processed in files loaded through `context.fileName`.
- **Gemini Code Assist: not documented.** Its context-file docs mention no import syntax; the only
  `@` syntax is for adding a file to a chat prompt in IntelliJ [15]. The same page says agent mode in
  VS Code runs on the Gemini CLI, so CLI imports may work there, but that is an inference, not
  something the docs state.

Because Code Assist import support is unverified, the generated `GEMINI.md` keeps its full body under
both layouts below instead of becoming an `@AGENTS.md` pointer.

## What rails-ai-bridge writes for each

`rails ai:bridge` writes every format; `rails ai:bridge:<format>` writes one, using the format names
below. `config.context_layout` chooses between two layouts; see
[GUIDE — Options reference](GUIDE.md#options-reference) for the setting.

Under `:agents_md`, `rails ai:bridge:claude` writes `AGENTS.md` as well as `CLAUDE.md`. With the
default settings that replaces an existing `AGENTS.md` in full, hand-written text included; set
`config.output.managed_region = true` to keep text outside the generated block.

| Assistant | Format | `:per_assistant` (default) | `:agents_md` (opt-in) |
|---|---|---|---|
| Claude Code | `claude` | `CLAUDE.md` (full summary), `.claude/rules/rails-context.md`, `rails-schema.md`, `rails-models.md`, `rails-mcp-tools.md` | `CLAUDE.md` whose generated block is `@AGENTS.md` (text outside the block is kept); `rails-schema.md` and `rails-models.md` get `paths:` frontmatter |
| Codex, Cursor / Grok Build, and any `AGENTS.md` reader (shared) | `codex` | `AGENTS.md` (full summary) | `AGENTS.md` is the one full summary, always written when `CLAUDE.md` is |
| Cursor | `cursor` | `.cursor/rules/rails-engineering.mdc`, `rails-project.mdc`, `rails-models.mdc`, `rails-controllers.mdc`, `rails-mcp-tools.mdc` | Same minus `rails-project.mdc` (Cursor reads the summary from `AGENTS.md`, which this task does not write: run `rails ai:bridge:codex` too) |
| Devin | `devin` | `.devin/rules/rails-context.md`, `rails-mcp-tools.md` (the `:devin` format is deprecated, removed in 6.0) | Same minus `rails-context.md` (Devin reads `AGENTS.md`, which this task does not write: run `rails ai:bridge:codex` too) |
| GitHub Copilot | `copilot` | `.github/copilot-instructions.md`, `.github/instructions/rails-models.instructions.md`, `rails-controllers.instructions.md`, `rails-mcp-tools.instructions.md` | Same, full bodies |
| Gemini | `gemini` | `GEMINI.md` (full summary) | Same, full body |
| Programmatic | `json` | `.ai-context.json` | Same |

[`spec/fixtures/golden/`](../spec/fixtures/golden/) holds both layouts' output for a fixed sample
app. [`context_layout_golden_spec.rb`](../spec/lib/rails_ai_bridge/serializers/context_layout_golden_spec.rb)
renders it again on each run and fails on any difference.
[`assistant_compatibility_spec.rb`](../spec/lib/rails_ai_bridge/serializers/assistant_compatibility_spec.rb)
checks those trees against the OpenCode and VS Code / Copilot contracts in both layouts: a full
`AGENTS.md` [20], `.github/copilot-instructions.md`, and `applyTo` frontmatter on every
`.github/instructions/*.instructions.md` [8][10].

Under `:agents_md` with `omit_tool_table_with_mcp = true` and a `.mcp.json` in the output directory,
the MCP tool table becomes a short pointer and the `rails-mcp-tools` rule files (Claude, Cursor,
Devin, Copilot) are not written. Files left on disk from the default layout are never deleted.

### MCP config the install generator writes

- Always: `.mcp.json` at the project root (`mcpServers`, entry with `"type": "stdio"`). Claude Code
  reads it, and VS Code lists workspace-root `.mcp.json` as a Copilot MCP location ("existing
  workspace-root `.mcp.json` files remain available") [9]. The entry sets `"type"` explicitly because
  VS Code's examples always do.
- With `--mcp-clients=cursor,codex,gemini` (or `all`): `.cursor/mcp.json`, `.codex/config.toml` and
  `.gemini/settings.json`. See [the generator README](../lib/generators/rails_ai_bridge/README.md).
- Not written: `.vscode/mcp.json` (its editor-managed `servers` format belongs to the Local harness
  VS Code deprecates [9]; the root `.mcp.json` covers VS Code), Devin (web app settings or
  `.devin/mcp_config.json`, see [devin-setup.md](devin-setup.md)) and the Copilot cloud agent
  (repository settings).

### HTTP transport

`rails ai:serve_http` and `auto_mount` serve MCP over **Streamable HTTP** (the `mcp` gem's
`StreamableHTTPTransport`), not the legacy SSE transport. Configure clients accordingly: Claude Code
and VS Code `type: "http"`, Gemini `httpUrl` (its `url` key means SSE), Codex `url`, Devin CLI a plain
`url`.

### Known gaps

No new serializer, setting or `--mcp-clients` value is proposed for these; each needs a user request
first.

1. **OpenCode instructions: no gap.** OpenCode reads `AGENTS.md` [20], which `rails ai:bridge` and
   `rails ai:bridge:codex` write in both layouts. The `opencode.json` `instructions` array is
   optional, so no OpenCode serializer is needed.
2. **VS Code / Copilot instructions: no gap.** The gem writes `.github/copilot-instructions.md` and
   `.github/instructions/*.instructions.md` with `applyTo` [8][10]. An `instructions.json` file is not
   a documented instruction format.
3. **OpenCode MCP config: real gap.** The install generator writes no OpenCode config, and OpenCode's
   docs name only `opencode.json` / `opencode.jsonc` (`mcp.servers`), not `.mcp.json` [21].
   Workaround: add a `"type": "local"` entry with `"command": ["bundle", "exec", "rails", "ai:serve"]` under
   `mcp.servers` by hand. A generator target is a follow-up issue.
4. **Grok Build terminal UI ignores `.mdc` rules** [3]. Workaround: commit `AGENTS.md`
   (`rails ai:bridge` or `rails ai:bridge:codex`).

## Sources

Fetched 2026-12-09 unless noted.

1. Claude Code memory — https://code.claude.com/docs/en/memory
2. Claude Code MCP — https://code.claude.com/docs/en/mcp
3. Cursor rules — https://cursor.com/docs/context/rules (308 redirect to https://docs.grok.com/build/agents-window/rules)
4. Cursor MCP — https://cursor.com/docs/context/mcp (308 redirect to https://docs.grok.com/build/agents-window/mcp)
5. Codex AGENTS.md — https://learn.chatgpt.com/docs/agent-configuration/agents-md (redirected from developers.openai.com/codex)
6. Codex config basics — https://learn.chatgpt.com/docs/config-file/config-basic
7. Codex MCP — https://learn.chatgpt.com/docs/extend/mcp?surface=cli
8. VS Code custom instructions — https://code.visualstudio.com/docs/agent-customization/custom-instructions (re-checked 2026-12-10)
9. VS Code MCP configuration — https://code.visualstudio.com/docs/agents/reference/mcp-configuration and https://code.visualstudio.com/docs/copilot/customization/mcp-servers
10. GitHub custom instructions support — https://docs.github.com/en/copilot/reference/custom-instructions-support and https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions
11. Copilot cloud agent MCP — https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/extend-coding-agent-with-mcp
12. Gemini CLI GEMINI.md — https://geminicli.com/docs/cli/gemini-md/
13. Gemini CLI memory import — https://geminicli.com/docs/reference/memport/
14. Gemini CLI MCP — https://geminicli.com/docs/tools/mcp-server/
15. Gemini Code Assist agent mode — https://docs.cloud.google.com/gemini/docs/codeassist/use-agentic-chat-pair-programmer and https://docs.cloud.google.com/gemini/docs/codeassist/agent-mode.md.txt
16. Devin Knowledge onboarding — https://docs.devin.ai/onboard-devin/knowledge-onboarding
17. Devin MCP — https://docs.devin.ai/work-with-devin/mcp
18. Devin CLI rules — https://docs.devin.ai/cli/extensibility/rules
19. Devin CLI MCP configuration — https://docs.devin.ai/cli/extensibility/mcp/configuration.md
20. OpenCode rules — https://opencode.ai/docs/rules/ (re-checked 2026-12-10)
21. OpenCode MCP servers — https://opencode.ai/docs/mcp-servers/
