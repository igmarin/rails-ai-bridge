#!/bin/sh
# rails-ai-bridge SessionStart hook for Claude Code.
#
# In a Rails app that uses rails-ai-bridge: runs `bin/rails ai:bridge:check` and,
# when it reports stale or missing files, `bin/rails ai:bridge:refresh` (rewrites only
# the formats already on disk), then prints one summary line (Claude Code adds SessionStart stdout to the session context).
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

# Never overwrite uncommitted edits: ai:bridge:refresh rewrites whole files without a backup.
stale_paths=$(printf '%s\n' "$check_output" | sed -n -E 's/^(.* )?([^ ]+) \((stale|missing)\)$/\2/p')
if [ -n "$stale_paths" ] && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  # Unquoted on purpose (one argument per path; paths have no spaces, they come from the
  # check's own list), with globbing off so `*`, `?` or `[` in a name stays literal.
  set -f
  # shellcheck disable=SC2086
  dirty=$(git status --porcelain -- $stale_paths 2>/dev/null)
  set +f
  if [ -n "$dirty" ]; then
    echo "rails-ai-bridge: ${stale_count} context file(s) are stale but have uncommitted changes; commit or stash them, then run bin/rails ai:bridge:refresh."
    exit 0
  fi
fi

# CONFIRM=0: an exported CONFIRM=1 would make ai:bridge:refresh prompt before overwriting.
if CONFIRM=0 bin/rails ai:bridge:refresh </dev/null >/dev/null 2>&1; then
  echo "rails-ai-bridge: regenerated ${stale_count} stale or missing file(s) with bin/rails ai:bridge:refresh; review and commit them."
else
  echo "rails-ai-bridge: ${stale_count} context file(s) are stale and regeneration failed; run bin/rails ai:bridge:refresh."
fi
exit 0
