## Pre-Plan: rails-ai-bridge 5.6.0 — catch-up, tech-debt removal, crucial improvements

### Verdict
Narrow to a non-breaking 5.6.0. The owner ruled out v6.0 now and the gem has a wide user base (companies and solo devs, 13k+ downloads), so every removal found by the review ships in 5.6 as a deprecation warning plus UPGRADING note, and the removal itself waits for 6.0.

### Brief
- **Problem:** LLM assistants misread Rails codebases and the gem that should fix it has drifted: per-tool context files duplicate each other (CLAUDE.md and GEMINI.md byte-identical), dev rake tasks leak into host apps, model introspection can silently return 0 models, docs and comparison data are stale, CI tests EOL Ruby/Rails.
- **User:** the owner (full-time Rails work from this week) plus companies and solo devs who use the gem to give assistants a map of their Rails apps. Today they get duplicated, partly wrong context and must re-explain the app to the assistant.
- **Hard constraints:** no breaking change in 5.6 (no removed config keys, constants, output formats or rake tasks); owner capacity ~10 h/day, full-time; must not copy rails-ai-context code; gem stays read-only toward the host database.
- **Non-goals:** v6.0 removals; copying rails-ai-context; host-DB writes; multi-project support (#266) and the full dependency graph (#265) in 5.6.
- **Success measure:** improve code quality and the assistant's first-iteration understanding of a Rails codebase, and help the user improve their dev process. No numeric threshold given yet.
- **Most likely failure:** scope sprawl across many parallel agents; 5.6 slips and nothing ships. Cost: weeks of full-time work with no release.
- **Most costly credible failure:** a 5.6 that breaks host apps on upgrade (boot error from a removed config setter, regenerated CLAUDE.md losing user content, gemspec allowlist dropping a generator template). Cost: broken CI/boot for companies on `bundle update`, trust loss for an OSS gem.

### Open Risks and Unknowns
- Success measure has no threshold and no baseline. What number, on which reference app, counts as "better first iteration"?
- Ruby floor: Ruby 3.2 is EOL (2026-04-01). Is dropping it in a minor release acceptable to the owner?
- Default for consolidated context layout: opt-in in 5.6, or default-on with escape hatch?
- Whether Gemini Code Assist expands `@` imports (decides if GEMINI.md can become a pointer).
- Performance on large apps is unmeasured (only a 6-model dummy app was timed; rubydex enrichment suspected quadratic).
- Codegraph/graphify indexes are gitignored; parallel agents in worktrees may read a stale or missing index.

### Document Rejection Criteria (proposed — owner to confirm)
- [ ] Every 5.6 item is tagged non-breaking, or names its deprecation warning and UPGRADING entry.
- [ ] Every item traces to a finding file in `tasks/research/` or an open issue.
- [ ] Every lane names the files it owns, and no two parallel lanes own the same file.
- [ ] Every lane has a verification gate that can be run (command or check), not "tested".
- [ ] A baseline measurement on 5.5.0 is taken before any behavior change lands.
- [ ] Issue closes/relabels are listed, not executed, until the owner approves.

### Handoff
Target: implementation roadmap for multi-agent execution → `tasks/roadmap-5.6.md`, built from this pre-plan and the five reports in `tasks/research/`.
