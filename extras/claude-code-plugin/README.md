# rails-ai-bridge Claude Code plugin

A Claude Code plugin with one SessionStart hook. When a session starts in a Rails
app that uses rails-ai-bridge, the hook runs `bin/rails ai:bridge:check`. If the
check lists stale or missing context files, the hook runs `bin/rails ai:bridge:refresh`,
which rewrites only the formats that already have files on disk, and prints one
line, which Claude Code adds to the session context. Formats you never installed
are neither reported nor written.

This folder is not part of the gem package.

## What the hook does

- It does nothing outside a Rails app: no `bin/rails` means no action.
- It does nothing when `Gemfile.lock` doesn't mention rails-ai-bridge.
- It prints nothing when the files are fresh.
- It prints nothing when the check fails for another reason. That covers a boot error, or a gem older than 5.6 that has no `ai:bridge:check` task.
- It always exits 0, so it never blocks a session. `hooks/hooks.json` sets a 120-second timeout.
- It runs on `startup` only, not on resume, clear or compact.

Regeneration writes files into your working tree (CLAUDE.md, AGENTS.md, rules
folders). Review the diff and commit it as usual.

The hook runs both tasks with no `CONTEXT_MODE` or `MERGE` env vars. If you
generate your files with those env vars rather than with initializer settings,
the hook sees the files as stale and regenerates them in default mode every
session. Move those settings into `config/initializers/rails_ai_bridge.rb`, or
don't use the plugin.

## Install

Try it for one session:

```bash
claude --plugin-dir /path/to/rails-ai-bridge/extras/claude-code-plugin
```

To install it permanently, add the folder to a plugin marketplace, then run
`/plugin install`. Claude Code's plugin docs cover both:
https://code.claude.com/docs/en/plugins-reference

## Files

- `.claude-plugin/plugin.json`: the plugin manifest.
- `hooks/hooks.json`: the SessionStart command hook.
- `scripts/session-start.sh`: the hook script, POSIX `sh` with no dependencies.

Specs: `spec/extras/claude_code_plugin_spec.rb` runs the script against a fake
`bin/rails`.
