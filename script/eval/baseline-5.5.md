# rails-ai-bridge 5.6 baseline: v5.5.0 vs main (#368)

Recorded 2026-12-09. `v5.5.0-18-g2b1930c` is main at 2b1930c; `lib/rails_ai_bridge/version.rb`
still says 5.5.0 there, so columns are labelled by `git describe`.

## Summary

- Session-start load barely moved between v5.5.0 and main: roughly -1% to +9% per assistant set.
  Copilot and Codex (`AGENTS.md`) grew most in absolute terms, about +130 approx tokens each (+5% and +9%).
  Cursor grew about +100 (+9%) and Devin about +55 (+7%). Claude rose 1.5%, and Gemini fell 0.5%.
  On main, Copilot is the largest set on both apps (about 2.7-2.8k approx tokens), just ahead of Claude
  (`CLAUDE.md` + `.claude/rules/*`). At v5.5.0, Claude was the largest.
- Cold `introspect` / `generate_context` take 0.12-0.20 s on both versions. The apps are tiny (6 and 3 models),
  so the differences are inside run-to-run noise.
- **Rubydex model enrichment grows quadratically.** In the synthetic app, the extra time with rubydex on
  goes 0.34 s -> 1.28 s -> 5.01 s at 50 -> 100 -> 200 models (about 3.9x per doubling; linear would be 2x).
  Without rubydex, `models` is linear at about 3.2-3.8 ms/model. At 200 models, rubydex is 88% of
  introspection time. v5.5.0 and main behave the same.

## Commands

```bash
V550=/path/to/scratch/v550                     # any directory outside the repo
git worktree add "$V550" v5.5.0
ruby script/eval/measure.rb --gem "$V550" --gem . --out /path/to/scratch/measure.md
ruby script/eval/scale.rb --gem "$V550"       # v5.5.0 scale table
ruby script/eval/scale.rb                     # main scale table
git worktree remove "$V550"
```

## Caveats

- One machine, one session. Another agent was working in a separate worktree at the same time,
  so background load is not controlled. Read differences under about 20 ms as noise.
- Both columns use main's copies of `spec/internal` and `examples/demo_app` as input. Only the gem's `lib/` differs.
- `spec/internal` runs drop `app/helpers/application_helper_spec.rb` from the temp copy. That tracked RSpec
  file sits in the autoload path, and outside RSpec `eager_load!` raises LoadError on it.
- `examples/demo_app` runs use its own `Gemfile.lock` (rubydex 0.4.2). `spec/internal` and the synthetic
  apps use the repo bundle (rubydex 0.4.4, mcp 1.13.0).
- "Session-start load" adds up every file in a set. Whether an assistant loads every rule file at session
  start depends on its frontmatter (`paths`/`globs`/`alwaysApply`), so these totals are an upper bound.
- `:standard` and `:full` give nearly identical markdown. The exceptions are the Claude rules on spec/internal
  (+3 lines, +30 approx tokens) and `.ai-context.json` everywhere, which shows the preset switch took effect.

## Measurements

- Gem checkouts: `v5.5.0`, `v5.5.0-18-g2b1930c`
- Ruby 4.0.10, Rails 8.1.4.1, Apple M2 Ultra, 24 cores, darwin25
- 3 fresh processes per cell; times are the median (min-max) of the timed call only, boot excluded
- Tokens are approx: bytes / 4. No tokenizer is used.

## spec/internal

Models (AR, from `:full` introspect): 6

| metric | v5.5.0 | v5.5.0-18-g2b1930c |
|---|---|---|
| cold `introspect` :standard (s) | 0.152 (0.149-0.154) | 0.123 (0.123-0.159) |
| cold `generate_context` :standard (s) | 0.156 (0.136-0.166) | 0.178 (0.156-0.191) |
| cold `introspect` :full (s) | 0.193 (0.191-0.203) | 0.201 (0.195-0.211) |
| cold `generate_context` :full (s) | 0.202 (0.202-0.205) | 0.201 (0.187-0.203) |

Session-start load per assistant file set (files / lines / approx tokens):

| set | preset | v5.5.0 | v5.5.0-18-g2b1930c |
|---|---|---|---|
| claude | :standard | 5 / 225 / 2675 | 5 / 223 / 2714 |
| claude | :full | 5 / 228 / 2705 | 5 / 226 / 2744 |
| codex | :standard | 1 / 99 / 1488 | 1 / 99 / 1617 |
| codex | :full | 1 / 99 / 1488 | 1 / 99 / 1617 |
| copilot | :standard | 4 / 209 / 2628 | 4 / 207 / 2761 |
| copilot | :full | 4 / 209 / 2628 | 4 / 207 / 2761 |
| cursor | :standard | 5 / 116 / 1118 | 5 / 116 / 1221 |
| cursor | :full | 5 / 116 / 1118 | 5 / 116 / 1221 |
| gemini | :standard | 1 / 110 / 1501 | 1 / 108 / 1493 |
| gemini | :full | 1 / 110 / 1501 | 1 / 108 / 1493 |
| devin | :standard | 2 / 86 / 741 | 2 / 86 / 797 |
| devin | :full | 2 / 86 / 741 | 2 / 86 / 797 |
| (.ai-context.json, not auto-loaded) | :standard | 1 / 1088 / 6801 | 1 / 1088 / 6847 |
| (.ai-context.json, not auto-loaded) | :full | 1 / 1408 / 8528 | 1 / 1408 / 8574 |

Generated files, `:standard` (lines / bytes / approx tokens):

| file | v5.5.0 | v5.5.0-18-g2b1930c |
|---|---|---|
| `.ai-context.json` | 1088 / 27205 / 6801 | 1088 / 27391 / 6847 |
| `.claude/rules/rails-context.md` | 50 / 1536 / 384 | 50 / 1722 / 430 |
| `.claude/rules/rails-mcp-tools.md` | 43 / 2213 / 553 | 43 / 2213 / 553 |
| `.claude/rules/rails-models.md` | 11 / 618 / 154 | 11 / 618 / 154 |
| `.claude/rules/rails-schema.md` | 11 / 328 / 82 | 11 / 328 / 82 |
| `.cursor/rules/rails-controllers.mdc` | 14 / 405 / 101 | 14 / 405 / 101 |
| `.cursor/rules/rails-engineering.mdc` | 29 / 1482 / 370 | 29 / 1876 / 469 |
| `.cursor/rules/rails-mcp-tools.mdc` | 38 / 1339 / 334 | 38 / 1339 / 334 |
| `.cursor/rules/rails-models.mdc` | 17 / 618 / 154 | 17 / 618 / 154 |
| `.cursor/rules/rails-project.mdc` | 18 / 631 / 157 | 18 / 649 / 162 |
| `.devin/rules/rails-context.md` | 62 / 2276 / 569 | 62 / 2498 / 624 |
| `.devin/rules/rails-mcp-tools.md` | 24 / 691 / 172 | 24 / 691 / 172 |
| `.github/copilot-instructions.md` | 134 / 7843 / 1960 | 132 / 8167 / 2041 |
| `.github/instructions/rails-controllers.instructions.md` | 11 / 216 / 54 | 11 / 216 / 54 |
| `.github/instructions/rails-mcp-tools.instructions.md` | 50 / 2168 / 542 | 50 / 2375 / 593 |
| `.github/instructions/rails-models.instructions.md` | 14 / 288 / 72 | 14 / 288 / 72 |
| `AGENTS.md` | 99 / 5955 / 1488 | 99 / 6469 / 1617 |
| `CLAUDE.md` | 110 / 6005 / 1501 | 108 / 5975 / 1493 |
| `GEMINI.md` | 110 / 6005 / 1501 | 108 / 5975 / 1493 |

## examples/demo_app

Models (AR, from `:full` introspect): 3

| metric | v5.5.0 | v5.5.0-18-g2b1930c |
|---|---|---|
| cold `introspect` :standard (s) | 0.143 (0.133-0.143) | 0.143 (0.142-0.152) |
| cold `generate_context` :standard (s) | 0.164 (0.153-0.165) | 0.155 (0.152-0.165) |
| cold `introspect` :full (s) | 0.178 (0.155-0.179) | 0.159 (0.156-0.162) |
| cold `generate_context` :full (s) | 0.180 (0.180-0.181) | 0.174 (0.167-0.181) |

Session-start load per assistant file set (files / lines / approx tokens):

| set | preset | v5.5.0 | v5.5.0-18-g2b1930c |
|---|---|---|---|
| claude | :standard | 5 / 219 / 2599 | 5 / 217 / 2638 |
| claude | :full | 5 / 219 / 2599 | 5 / 217 / 2638 |
| codex | :standard | 1 / 97 / 1484 | 1 / 97 / 1613 |
| codex | :full | 1 / 97 / 1484 | 1 / 97 / 1613 |
| copilot | :standard | 4 / 208 / 2584 | 4 / 206 / 2717 |
| copilot | :full | 4 / 208 / 2584 | 4 / 206 / 2717 |
| cursor | :standard | 5 / 117 / 1100 | 5 / 117 / 1203 |
| cursor | :full | 5 / 117 / 1100 | 5 / 117 / 1203 |
| gemini | :standard | 1 / 113 / 1476 | 1 / 111 / 1468 |
| gemini | :full | 1 / 113 / 1476 | 1 / 111 / 1468 |
| devin | :standard | 2 / 86 / 765 | 2 / 86 / 820 |
| devin | :full | 2 / 86 / 765 | 2 / 86 / 820 |
| (.ai-context.json, not auto-loaded) | :standard | 1 / 634 / 3815 | 1 / 634 / 3861 |
| (.ai-context.json, not auto-loaded) | :full | 1 / 881 / 5197 | 1 / 881 / 5243 |

Generated files, `:standard` (lines / bytes / approx tokens):

| file | v5.5.0 | v5.5.0-18-g2b1930c |
|---|---|---|
| `.ai-context.json` | 634 / 15260 / 3815 | 634 / 15446 / 3861 |
| `.claude/rules/rails-context.md` | 47 / 1673 / 418 | 47 / 1859 / 464 |
| `.claude/rules/rails-mcp-tools.md` | 43 / 2213 / 553 | 43 / 2213 / 553 |
| `.claude/rules/rails-models.md` | 8 / 372 / 93 | 8 / 372 / 93 |
| `.claude/rules/rails-schema.md` | 8 / 234 / 58 | 8 / 234 / 58 |
| `.cursor/rules/rails-controllers.mdc` | 13 / 329 / 82 | 13 / 329 / 82 |
| `.cursor/rules/rails-engineering.mdc` | 29 / 1482 / 370 | 29 / 1876 / 469 |
| `.cursor/rules/rails-mcp-tools.mdc` | 38 / 1339 / 334 | 38 / 1339 / 334 |
| `.cursor/rules/rails-models.mdc` | 14 / 433 / 108 | 14 / 433 / 108 |
| `.cursor/rules/rails-project.mdc` | 23 / 819 / 204 | 23 / 837 / 209 |
| `.devin/rules/rails-context.md` | 62 / 2369 / 592 | 62 / 2591 / 647 |
| `.devin/rules/rails-mcp-tools.md` | 24 / 691 / 172 | 24 / 691 / 172 |
| `.github/copilot-instructions.md` | 137 / 7792 / 1948 | 135 / 8116 / 2029 |
| `.github/instructions/rails-controllers.instructions.md` | 10 / 181 / 45 | 10 / 181 / 45 |
| `.github/instructions/rails-mcp-tools.instructions.md` | 50 / 2168 / 542 | 50 / 2375 / 593 |
| `.github/instructions/rails-models.instructions.md` | 11 / 198 / 49 | 11 / 198 / 49 |
| `AGENTS.md` | 97 / 5939 / 1484 | 97 / 6453 / 1613 |
| `CLAUDE.md` | 113 / 5905 / 1476 | 111 / 5875 / 1468 |
| `GEMINI.md` | 113 / 5905 / 1476 | 111 / 5875 / 1468 |

## Synthetic scale check

The apps come from `script/eval/scale.rb`: N chained models, each with belongs_to/has_many, an enum,
a validation, a scope and a callback, plus a matching `db/schema.rb`. Each cell is the median of
3 cold processes, and every process gets a fresh copy of the app. Every run checked that all N
models were introspected.

### v5.5.0

| models | `models` only, rubydex on | `models` only, rubydex off | full `:standard` introspect, rubydex on | rubydex share of `models` (on - off) |
|---|---|---|---|---|
| 50 | 0.501 s (10.03 ms/model) | 0.182 s (3.65 ms/model) | 0.609 s (12.19 ms/model) | 0.319 s |
| 100 | 1.621 s (16.21 ms/model) | 0.340 s (3.40 ms/model) | 1.723 s (17.23 ms/model) | 1.281 s |
| 200 | 5.703 s (28.51 ms/model) | 0.651 s (3.25 ms/model) | 5.816 s (29.08 ms/model) | 5.052 s |

### main (2b1930c)

| models | `models` only, rubydex on | `models` only, rubydex off | full `:standard` introspect, rubydex on | rubydex share of `models` (on - off) |
|---|---|---|---|---|
| 50 | 0.532 s (10.64 ms/model) | 0.190 s (3.80 ms/model) | 0.609 s (12.18 ms/model) | 0.342 s |
| 100 | 1.616 s (16.16 ms/model) | 0.339 s (3.39 ms/model) | 1.737 s (17.37 ms/model) | 1.277 s |
| 200 | 5.633 s (28.17 ms/model) | 0.620 s (3.10 ms/model) | 5.684 s (28.42 ms/model) | 5.014 s |

How the rubydex time grows: t100/t50 = 3.7-4.0 and t200/t100 = 3.9 on both versions. A ratio of 4 per
doubling means O(n²). The likely cause is in `introspectors/model_semantic_enrichment.rb`: for each model,
`adapter.ancestors(name).flat_map { adapter.descendants(ancestor) }`, and `descendants("ApplicationRecord")`
returns every model. The O(n²) growth is measured; the cause is inferred from reading the code, not profiled.
Extrapolated, a 500-model app would spend about 30 s in this step.
