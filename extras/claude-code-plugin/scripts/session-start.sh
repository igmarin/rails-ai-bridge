#!/bin/sh
# rails-ai-bridge SessionStart hook for Claude Code.
#
# In a Rails app that uses rails-ai-bridge: runs `bin/rails ai:bridge:check` and,
# when it reports stale or missing files, `bin/rails ai:bridge`, then prints one
# summary line (Claude Code adds SessionStart stdout to the session context).
# Anywhere else, or on any error, it prints nothing. It always exits 0, so it
# never blocks or fails a session.

dir="${CLAUDE_PROJECT_DIR:-$PWD}"
cd "$dir" 2>/dev/null || exit 0

[ -x bin/rails ] || exit 0
grep -q 'rails-ai-bridge' Gemfile.lock 2>/dev/null || exit 0

# </dev/null: never let a prompt read the hook's stdin JSON or wait for input.
check_output=$(bin/rails ai:bridge:check </dev/null 2>/dev/null)
check_status=$?
[ "$check_status" -eq 1 ] || exit 0

# Exit 1 also covers boot errors and gems older than 5.6 (no such task):
# only regenerate when the check itself listed stale or missing files.
stale_count=$(printf '%s\n' "$check_output" | grep -c -E '\((stale|missing)\)$')
[ "$stale_count" -gt 0 ] || exit 0

# CONFIRM=0: an exported CONFIRM=1 would make ai:bridge prompt before overwriting.
if CONFIRM=0 bin/rails ai:bridge </dev/null >/dev/null 2>&1; then
  echo "rails-ai-bridge: regenerated ${stale_count} stale or missing file(s) with bin/rails ai:bridge; review and commit them."
else
  echo "rails-ai-bridge: ${stale_count} context file(s) are stale and regeneration failed; run bin/rails ai:bridge."
fi
exit 0
