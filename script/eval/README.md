# script/eval: context measurement and eval harness

Dev-only tooling for issue #368. It is not part of the gem. Nothing here calls a model
unless you pass `--live`.

## Measure generated context (one command)

```bash
ruby script/eval/measure.rb --out tmp/eval-report.md
```

For each reference app (`spec/internal`, `examples/demo_app`) and each preset
(`:standard`, `:full`), this runs a cold `introspect` and a cold `generate_context` in
fresh processes (3 runs each, median). Every run works on a temp copy of the app, so the
reference apps are never written. The report lists per-file lines, bytes and approx tokens
(bytes / 4), the totals per assistant file set, and the model count.

To compare gem versions side by side, pass each checkout:

```bash
git worktree add /tmp/rab-v5.5.0 v5.5.0
ruby script/eval/measure.rb --gem /tmp/rab-v5.5.0 --gem . --out tmp/eval-report.md
```

`--gem` prepends that checkout's `lib/` to the load path. The bundle (this repo's
`Gemfile`, or the app's own `Gemfile`) still supplies the dependencies. Other options:
`--runs N` and `--apps internal,demo`.

### A real app

```bash
REFERENCE_APP_PATH=/path/to/app ruby script/eval/measure.rb --apps reference
```

The app is booted from a temp copy with its own `Gemfile`, so its bundle must include
`rails-ai-bridge` and its runtime dependencies. The report section for it contains only
aggregate numbers: no app name, model names, paths or per-file table. Do not commit it.

## Synthetic scale check

```bash
ruby script/eval/scale.rb --sizes 50,100,200
```

This generates throwaway combustion apps with N chained models in a temp dir. It times
cold introspection of `models` with rubydex on and off, plus a whole `:standard`
introspect. The apps are deleted afterwards unless you pass `--keep DIR`.

## Question set

`questions.yml` holds 22 questions about `examples/demo_app`. Each one has an expected
answer taken from the app's files, plus keyword terms for scoring.

```bash
ruby script/eval/run_questions.rb                      # dry run: prompts + expected answers, no network
ruby script/eval/run_questions.rb --score answers.json # score saved answers offline
```

`--live` is paid. It needs `gem install anthropic` (this gem's Gemfile deliberately leaves
it out) and credentials (`ant auth login`, or set `ANTHROPIC_API_KEY`). It asks
`claude-opus-5-5` each question twice: once with no context, once with
`examples/demo_app/CLAUDE.md` prepended (use `--context FILE` to pick another file). Get
the owner's approval before running it.

Keyword scoring is coarse. It catches missing facts and some wrong ones, not every wrong
answer. Read the saved answers before you trust a score.

## Recorded baseline

`baseline-5.5.md` holds the v5.5.0 vs main numbers and the commands that produced them.
