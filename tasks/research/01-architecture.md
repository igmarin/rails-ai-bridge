# rails-ai-bridge 5.5.0: architecture and tech-debt review

**Scope:** a read-only review of structure and boundaries, not style. Nothing in the repo was edited. `git status` is still clean; the only side effect was regenerating the gitignored `coverage/` during an rspec dry-run.

**Entry points inspected:**
- `lib/rails_ai_bridge.rb` (public API)
- `engine.rb`, `server.rb`, `resources.rb`, `middleware.rb`, `http_transport_app.rb`
- `tools/` (22 classes)
- `introspector.rb` and `introspectors/`
- `serializers/` (including `providers/`, `providers/collaborators/`, `formatters/`)
- `registry/`, `config/` and `configuration.rb`
- `tasks/rails_ai_bridge.rake` and `lib/tasks/*.rake`
- `generators/`
- `Archspec.rb`, the gemspec, the Gemfiles and `.github/workflows/`

**How evidence was gathered:**
- grep, plus a reference-count script over every class and module in `lib/`.
- Runtime checks: `RailsAiBridge::Engine.paths["lib/tasks"]`, `Gem::Specification#files`, `archspec check` and `rspec --dry-run`.
- A rubocop run with stricter metric limits.

**Size:** 288 Ruby files, 27,787 lines in `lib/`.

---

## 1. Boundary and structure findings

### F1. Dev-only rake tasks leak into every host app
**Severity:** High

**Affected file:** `lib/tasks/perf.rake`, `lib/tasks/quality.rake`, `lib/tasks/zeitwerk.rake`; `Rakefile:8`; `lib/rails_ai_bridge/engine.rb:56-58`.

**Risk:**
- `RailsAiBridge::Engine.root` resolves to the gem root.
- Rails' `Engine#run_tasks_blocks` (railties 8.1, `engine.rb:686`) loads `paths["lib/tasks"]` (`**/*.rake`) by default.
- I checked this at runtime: `Engine.paths["lib/tasks"].existent` returns all three files, and the gemspec ships them (`Gem::Specification#files` lists `lib/tasks/*.rake`).
- As a result, every host app's `rails -T` gains `perf:generate_baseline`, `perf:compare`, `docs:yard`, `quality:reek` and `rails_ai_bridge:check_zeitwerk`.
- `perf.rake` requires `combustion` and `../../spec/support/perf_baseline`. Neither ships, so it crashes if run.
- Rake appends actions when task names collide. A host app's own `docs:yard` or `quality:reek` would run both its own body and the gem's.

**Improvement:**
- Move the three files to `rakelib/`, which Rake autoloads in the repo only. Delete the `Dir.glob('lib/tasks/*.rake')` line in `Rakefile`.
- Fix the `lib_dir` math in `zeitwerk.rake` (`File.expand_path('..', __dir__)`) and the path in `spec/lib/tasks/*` / `spec/lib/rails_ai_bridge/tasks/quality_rake_spec.rb`.

**Evidence:** I ran `bundle exec ruby -e 'require "rails"; require "rails_ai_bridge"; p RailsAiBridge::Engine.paths["lib/tasks"].existent'`, which prints the 3 files. Then I read `railties-8.1.4.1/lib/rails/engine.rb:684-687`.

### F2. The gem package ships repo tooling and design docs
**Severity:** Medium

**Affected file:** `rails-ai-bridge.gemspec` (the `spec.files` reject list).

**Risk:**
- The reject list only drops `bin/ test/ spec/ features/ examples/ .git .github appveyor Gemfile`.
- `Gem::Specification#files` therefore also includes:
  - root files: `Archspec.rb`, `repomix.config.json`, `server.json`
  - all of `docs/`, including `docs/archive/*`, `docs/design/*` and `docs/diagrams/how-it-works.html`
  - dot-config files: `.reek.yml` (1,332 lines), `.rubocop*.yml`, `.mutant.yml`, `.aider.conf.yml`, `.coderabbit.yaml`, `.graphifyignore`, `.markdownlint.json`, `.yardopts`, `.rspec`, `.ruby-version`
  - the repo's own `AGENTS.md`, `CLAUDE.md` and `GEMINI.md`
  - `Rakefile`
- This bloats installs and ships internal AI-assistant instructions to users. It is also the delivery path for F1.

**Improvement:** switch to an allowlist:

```ruby
spec.files = Dir['lib/**/*', 'exe/*', 'LICENSE', 'README.md', 'CHANGELOG.md', 'UPGRADING.md']
```

You can keep `SECURITY.md` and `docs/GUIDE.md` if you want them on rubygems.org.

### F3. Two semantic config flags are documented but nothing reads them
**Severity:** Medium

**Affected file:**
- `lib/rails_ai_bridge/config/rubydex.rb:17,20` (`semantic_introspector_enabled`, `semantic_context_depth`)
- `configuration.rb:145-146` (delegators)
- `docs/GUIDE.md:681-682, 1198, 1202, 1229-1230`

**Risk:**
- Neither attribute is read anywhere in `lib/` outside its definition and its delegator.
- GUIDE tells users to set `config.semantic_introspector_enabled = true`. Only the next line, `config.introspectors += %i[semantic]`, does anything.
- GUIDE also documents `semantic_context_depth` (`:summary/:standard/:full`) as controlling generated-file depth. It has no effect.
- Users tune knobs that do nothing.

**Improvement:** either delete both attributes and their GUIDE rows (keep a no-op writer that warns, removed in 6.0), or wire `semantic_context_depth` into `Formatters::Sections::SemanticFormatter`. Deleting is the smaller change.

### F4. The registry manifest is loaded in 7 places with different error contracts
**Severity:** Medium

**Affected file:**
- `resources.rb:389-397` (`load_registry_manifest`)
- `tools/list_context_providers.rb:75-83`
- `tools/get_provider_context.rb:96-104`
- `doctor/checkers/registry_checker.rb:77`
- `registry.rb:166-171` (`write_lockfile`)
- `registry.rb:178-196` (`build_resolver_uncached`)
- `tasks/rails_ai_bridge.rake:318`
- In addition, 5 tools each define their own `manifest_path` wrapper: `use_skill.rb:52`, `resolve_skill.rb:77`, `use_agent.rb:49`, `list_registry.rb:98`, `list_context_providers.rb:70`.

**Risk:**
- The loaders return differently on failure: `nil`, `:missing` / `:malformed`, or a raise.
- `get_provider_context.rb:101` rescues `JSON::ParserError`, which can never arrive, because `RegistryManifest.from_file` (`registry_manifest.rb:52-58`) already converts it to `ArgumentError`.
- Every MCP call re-parses the file from disk.
- A change to manifest semantics needs edits in about 7 files.

**Improvement:** add `Registry.load_manifest(config = RailsAiBridge.configuration.registry)`. It returns `[manifest, status]` (or a small Result) and is optionally memoized through the existing `ProviderRequestScope`. Point the 7 call sites at it.

### F5. A Service / Result / ServiceErrors framework with one consumer
**Severity:** Medium

**Affected file:** `lib/rails_ai_bridge/service.rb` (55 lines), `service/result.rb` (92), `service_errors.rb` (43). The only consumer is `rubydex_adapter/incremental_indexer.rb:56-100`.

**Risk:**
- `RailsAiBridge::Service` has zero subclasses in `lib/`.
- Of 7 `ServiceErrors` classes, only `ValidationError` and `BaseError` are referenced. `NotFoundError`, `AuthorizationError`, `SerializationError`, `ConfigurationError` and `IntrospectionError` are referenced only by `service_errors_spec.rb`.
- About 190 lines plus specs, and an Archspec `:core` component, exist for one internal caller. This is indirection without a responsibility.

**Improvement:**
- Make `IncrementalIndexer` return a plain `Data.define(:ok, :graph, :file_mtimes, :errors)` and raise `ArgumentError` for an unsupported operation.
- Delete `Service`, `Service::Result`, `ServiceErrors` and their specs.
- These are public constants, so mark them `@api private` now and delete them in 6.0 (or now, if you treat them as internal).

### F6. Duplicated presentation logic across tools, serializers and collaborators
**Severity:** Medium

**Affected file:**
- `tools/get_conventions.rb:66-103` and `serializers/formatters/sections/conventions_formatter.rb:12-88`. `ARCH_LABELS`, `PATTERN_LABELS`, `humanize_arch` and `humanize_pattern` are byte-identical in both (checked with `diff`).
- Architecture lines are built three more ways, with different humanization:
  - `cursor_rules_serializer.rb:119` (raw keys, first 5)
  - `collaborators/rules_architecture_builder.rb:30` (`String#humanize`)
  - `base_provider_serializer.rb:143`
- The notable-gems key fallback `gems[:notable_gems] || gems[:notable] || gems[:detected]` is repeated in `devin_serializer.rb:45`, `cursor_rules_serializer.rb:113`, `base_provider_serializer.rb:304` and `collaborators/rules_notable_gems_builder.rb:75`.

**Risk:**
- `GemIntrospector` (`gem_introspector.rb:88`) emits only `:notable_gems`. Nothing in `lib/` produces `:notable` or `:detected` gem keys.
- So the fallback chain is dead compatibility code, kept alive by specs (`base_provider_serializer_spec.rb:430-435`, `rules_notable_gems_builder_spec.rb:24-32`).
- Label changes have to be made twice, and drift between the copies already shows up in output.

**Improvement:**
- Move the label tables into one module, e.g. `Serializers::ConventionLabels`, used by both the tool and the formatter.
- Collapse the gem fallback to `gems[:notable_gems]` and delete the fallback specs.

### F7. A security filter lives in the serializers layer but transport and tools depend on it
**Severity:** Medium

**Affected file:**
- `serializers/context_summary.rb`: `ContextSummary.safe_config_files`
- callers: `resources.rb:453`, `tools/get_conventions.rb:57`
- `context_summary.rb` is 417 lines and mixes route focus, DB size buckets, model relevance and config-file redaction.

**Risk:**
- Redaction of secret-bearing config paths is a policy concern. MCP resources and tools reach "down" into a markdown-formatting module to get it.
- Anyone refactoring serializers can silently weaken the MCP exposure filter.
- `ContextSummary` is also a grab-bag: 417 lines, several nested value classes.

**Improvement:** extract `safe_config_files`, and the secret-path patterns it uses, into a core helper next to `ExclusionHelper` (already in Archspec `:core`). Leave `ContextSummary` purely presentational.

### F8. `resources.rb` re-implements tool logic and is exempt from the module-length cop
**Severity:** Medium

**Affected file:**
- `lib/rails_ai_bridge/resources.rb`: 476 lines. `.rubocop.yml` excludes it from `Metrics/ModuleLength`; under a 150-line limit it measures 188/150.
- Duplicated pieces:
  - `read_view_resource` duplicates the `GetView` call to `ViewFileAnalyzer`.
  - `read_stimulus_resource` and `find_controller_by_name` duplicate `GetStimulus` lookup.
  - `context_provider_resources` and `read_context_provider` duplicate the `ListContextProviders` manifest walk.

**Risk:** a resource and its tool can disagree on lookup and error semantics. The cop exemption hides further growth.

**Improvement:**
- After F4, have resources call shared finders (`Registry.load_manifest`, a `StimulusLookup` the tool also uses).
- Split `STATIC_RESOURCES` definitions from the read handlers.
- Remove the rubocop exclusion.

### F9. Archspec gives weaker assurance than "passed" suggests
**Severity:** Medium

**Affected file:** `Archspec.rb`; the CI job at `.github/workflows/ci.yml:79-80`.

**Risk:**
- `bundle exec archspec check` passes but reports 1,256 unresolved constant references and 7,264 calls with unknown receivers. Much of the dependency graph is not actually checked.
- `app_scope.rb` (used by 14 files), `boot_manager.rb` and `static_app.rb` sit outside every component, so their dependencies are unconstrained.
- The glob `lib/rails_ai_bridge/tasks/**/*.rb` matches nothing; the task file is `.rake`. So `RakeHelpers` is unchecked.
- The comment says "the 20 built-in tools". `Server::TOOLS` has 22, and 20 are visible by default because `DATA_TOOLS` is gated (`server.rb:62-82`). This is ambiguous wording rather than a wrong number.

**Improvement:**
- Put `app_scope.rb`, `static_app.rb` and `boot_manager.rb` in `:core` / `:host_integration`.
- Accept that `.rake` is not analyzed, or move `RakeHelpers` to `lib/rails_ai_bridge/rake_helpers.rb`.
- Reword the tools comment.

### F10. The rake file carries presentation logic and pollutes the host's global namespace
**Severity:** Low

**Affected file:** `lib/rails_ai_bridge/tasks/rails_ai_bridge.rake` (419 lines).

**Risk:**
- It defines a top-level `ASSISTANT_TABLE` constant on the host's `Object` (lines 5-17), plus `RailsAiBridge::STATUS_ICONS` and `RakeHelpers` inside a `.rake` file.
- The `inspect` task (lines 205-245) formats introspection output inline.
- The `bridge_for` description (line 119) omits `gemini`.

**Improvement:**
- Move `RakeHelpers`, the table and `STATUS_ICONS` to `lib/rails_ai_bridge/rake_helpers.rb`, which Zeitwerk loads and Archspec checks.
- Keep the `.rake` file as thin task declarations.

### F11. One-line formatter classes and empty base classes
**Severity:** Low

**Affected file:**
- `serializers/formatters/providers/*`: 14 files, 12-28 lines each. Most are a single call to `RegenerationFooter.markdown(...)` or `SharedAssistantGuidance.*`.
- `formatters/providers/base.rb` and `formatters/sections/base.rb` are empty subclasses.
- `providers/base.rb` has 2 subclasses.

**Risk:** about 300 lines of indirection; adding a format means touching four or more files.

**Improvement:** replace the header/footer classes with a per-format hash of lambdas inside `MarkdownSerializer`, or a `FORMAT_CHROME` table. Do it after the 6.0 legacy removal deletes the rules header/footer.

### F12. A mixin used by one class that calls its own private method via `send`
**Severity:** Low

**Affected file:** `introspectors/model_semantic_enrichment.rb` (included only by `model_introspector.rb:8`; `send(:collect_related_models, ...)` at `:51`).

**Risk:** a one-user concern with a `send` workaround. The split hides the model introspector's real size.

**Improvement:** inline it into `ModelIntrospector`, or make it a plain collaborator object (`ModelSemanticEnricher.new(adapter).similar_to(model)`).

No other `include`/`extend` target is a problem. `Truncatable`, `UsageFormatter` and `CommandHelp` each have 2 to 4 users.

---

## 2. Dead and near-dead code

| Item | Evidence | Verdict |
|---|---|---|
| `AssistantFormatsPreference` (82 lines) | Zero references in `lib/` outside its own file. No generator, rake or `.tt` file writes or reads `config/rails_ai_bridge/install.yml`. Only `spec/.../assistant_formats_preference_spec.rb` and `docs/archive/review-workflow-report.md` mention it. It is listed in Archspec `:runtime_context`. | **Dead. Delete** the class, its spec and the Archspec entry. |
| `Registry::ProtocolError`, `Registry::ResponseTooLargeError` (14 lines each) | Never raised or rescued in `lib/`. Mentioned only in `docs/v5/context-providers-design.md`. | Dead public constants. Delete in 6.0, or now if you treat them as internal. |
| `Service`, `Service::Result`, 5 of 7 `ServiceErrors` | See F5. | Near-dead (one consumer). |
| `LegacyAgentFiles` and the `config.output.legacy_agent_files` flag | Default `false`. The CHANGELOG (around line 126) promises removal in 6.0. It gates `.cursorrules`, `.devinrules` and `.codex/README.md`. | Planned compat shim. Remove in 6.0 (see the cluster below). |
| `.cursorrules`-only cluster | `RulesSerializer` → `RulesOrchestrator` → `Collaborators::RulesDocumentBuilder` + `RulesStackOverviewBuilder` / `RulesArchitectureBuilder` / `RulesKeyConsiderationsBuilder` / `RulesNotableGemsBuilder` / `RulesModelSectionBuilder`, plus `Formatters::Providers::RulesHeaderFormatter` / `RulesFooterFormatter`, plus `CodexSupportSerializer` (`.codex/README.md`) and `legacy_agent_files.rb`. **681 lines in total.** All reachable only when `legacy_agent_files = true`. | Delete in 6.0. **Keep** `DevinSerializer` (used by `devin_rules_serializer.rb:40`) and `McpToolReferenceFormatter` (used by `mcp_guide_formatter.rb`). Also remove the `cursor` and `devin` entries from `FORMAT_MAP` / `Factory::REGISTRY` and the `codex` entry from `SPLIT_REGISTRY`, then verify split rules still work. |
| Legacy registry paths | `config/registry.rb:17-24, 53-82` (`LEGACY_REGISTRY_MANIFEST_PATH`, `LEGACY_LOCKFILE_PATH`, a pre-4.2.0 fallback). | Compat shim from 4.2. Candidate for 6.0 removal; add an UPGRADING note. |
| `:notable` / `:detected` gem keys | See F6. | Dead fallback code. |
| `semantic_introspector_enabled`, `semantic_context_depth` | See F3. | Dead flags. |
| `rubocop-rails-omakase` (Gemfile) | Never inherited in `.rubocop.yml`. `doc_parity_spec` even forbids claiming the omakase style. | Unused dev dependency. Remove. |
| `skunk` (Gemfile) and its comment | Commit `1a6dc63` ("no more skunk") removed it from CI only. The Gemfile still pins `skunk ~> 0.5`, the reek pin's comment cites RubyCritic, and `Gemfile-mutation.lock` still includes it. `docs/COVERAGE.md:54-59`, `CONTRIBUTING.md` and `docs/port-registry-resolution.md` still mention skunk. | Leftover. Finish the removal. Re-check whether the `reek ~> 6.5.0` pin is still needed once RubyCritic is gone. |
| `TimezoneIntrospector` | Not in `BUILTIN_INTROSPECTORS`. Used internally by `config_introspector.rb:14`. | Alive (a sub-collaborator). Fine. |

My reference-count script also flagged about 60 nested value classes with zero outside references (`StackOverviewBuilder::*`, `ModelLineFormatter::*`, `ContextFileSerializer::*Layout` and similar). They are file-private helpers, which is expected. Volume is the only concern: `stack_overview_builder.rb` alone defines 13 nested classes in 232 lines.

---

## 3. Size hotspots

**Largest files (wc -l):**

| Lines | File |
|---|---|
| 484 | `introspectors/schema/static_structure_sql_parser.rb` |
| 476 | `resources.rb` (module-length cop excluded) |
| 431 | `generators/rails_ai_bridge/install/install_generator.rb` |
| 419 | `tasks/rails_ai_bridge.rake` |
| 417 | `serializers/context_summary.rb` |
| 411 | `registry/skill_source_resolver.rb` |
| 355 | `rubydex_adapter.rb` |
| 344 | `serializers/context_file_serializer.rb` |
| 335 | `serializers/providers/collaborators/model_line_formatter.rb` |
| 334 | `registry/pack_resolver.rb` |
| 320 | `tools/get_context/resolver.rb` (class 237 lines vs a 240 limit) |
| 320 | `rubydex_adapter/incremental_indexer.rb` |
| 318 | `serializers/providers/cursor_rules_serializer.rb` |
| 310 | `serializers/providers/base_provider_serializer.rb` |

**Debt in the metric limits, not the todo file:**
- `.rubocop_todo.yml` has only 2 entries.
- `.rubocop.yml` raises the limits instead: ClassLength 240, ModuleLength 240, MethodLength 70, AbcSize 110, Cyclomatic/Perceived 35.
- With stricter limits (Class 150 / Method 25 / Abc 40) the count is **46 offenses in 29 files**, including 9 classes over 150 lines:
  - `registry_checker`
  - `static_structure_sql_parser`
  - `pack_resolver`
  - `resources`
  - `rubydex_adapter`
  - `base_provider_serializer`
  - `claude_rules_serializer`
  - `get_context/composer`
  - `get_context/resolver`
- `.reek.yml` is 1,332 lines, and there are 57 inline `:reek:` suppressions in `lib/`.

**Serializers folder by sub-directory:**

| Lines | Directory |
|---|---|
| 1,860 | `providers/` |
| 1,091 | `providers/collaborators/` |
| 1,103 | `formatters/sections/` (29 classes) |
| 308 | `formatters/providers/` |

The duplication is listed in F6 and F11. About 681 of these lines disappear with the 6.0 legacy removal.

---

## 4. Doc and config drift

| Claim | Where | Actual | Status |
|---|---|---|---|
| 22 MCP tools | CLAUDE.md, AGENTS.md, CONTRIBUTING.md, `server.json`, GUIDE | `Server::TOOLS` has 22 (20 visible by default; `Query` and `ReadLogs` gated by `enable_data_tools`) | OK. Consider stating "20 by default + 2 opt-in data tools". |
| `:standard` 9 / `:full` 28 introspectors | CLAUDE.md, AGENTS.md, README:196, GUIDE | `PRESETS` sizes are 9 and 28 | OK |
| `:full` 27, `non_ar_models` optional, `.codex/` split rules | **GEMINI.md:33-35, :12** | 28; `non_ar_models` is in `:full`; `.codex/` is legacy | **Drifted.** `doc_parity_spec` checks only AGENTS.md and CLAUDE.md, so GEMINI.md is unguarded. |
| `:regulated` preset | `configuration.rb:33`, the generator | Not mentioned in CLAUDE.md or README | Missing from docs |
| Serializer list | CLAUDE.md "Architecture" | Includes legacy `rules`; omits `codex_support`, `context_summary`, `json_serializer` as a separate class | Minor drift |
| "composes six config sub-objects" | `configuration.rb:6` | 9 sub-objects (auth, server, introspection, output, mcp, rubydex, registry, context_providers, static_analysis) | Drifted comment |
| "the 20 built-in tools" | `Archspec.rb` tools comment | 22 (20 visible by default) | Ambiguous |
| Skunk protects complexity | `docs/COVERAGE.md:54-59` | Removed from CI today | Drifted |
| `bridge_for` formats | rake desc line 119 | Missing gemini | Minor |

**Root and repo files:**

| File | Tracked? | Referenced? | Ships in gem? | Verdict |
|---|---|---|---|---|
| `Archspec.rb` | yes | **Live.** CI `ci.yml:79-80`, `.rubocop.yml`, `docs/design/*`; the fixture copy is used by `archspec_rules_spec.rb` | yes | Keep. Exclude it from the gem (F2). |
| `repomix.config.json` | yes | Only by `.aider.conf.yml`, `.gitignore`, `.graphifyignore` and AGENTS.md (a personal tooling config) | yes | Remove from the repo, or at least from the gem. |
| `server.json` | yes | **Live.** MCP Registry metadata; checked by `release_consistency_spec.rb` and `doc_parity_spec.rb`; documented in `docs/mcp-registry-submission.md` | yes | Keep. Exclude it from the gem. |
| `graphify-out/` | no (gitignored) | `explain_symbol/graphify_explorer.rb` and `code_intelligence_introspector.rb` read a *host app's* `graphify-out/` by design | no | A local artifact. Fine. |
| `coverage/` | no (gitignored) | CI uploads | no | Fine. |
| `docs/archive/` (2 files) | yes | README:453 links `gem-general-improvements.md`; `review-workflow-report.md` is unlinked and describes `AssistantFormatsPreference` as live | yes | Delete `review-workflow-report.md`. Drop the archive from the gem. |
| `.aider.conf.yml`, `.graphifyignore`, `.coderabbit.yaml` | yes | Personal/AI tooling (CodeRabbit is referenced in README) | yes | Keep in the repo if wanted. Exclude from the gem. |

---

## 5. Test-suite health

- **Count:** 241 spec files, 43,739 spec lines (1.6x the 27.8k lines of lib), **4,076 examples**. The `rspec --dry-run` load took 1.85s.
- **Coverage from the last full parallel run** (merged SimpleCov resultset; not re-measured here): line 96.73%, branch 90.83%.
- **Slowest areas,** summed from the persisted `spec/examples-*.txt` of the last parallel run (56.7s of example time in total):

| Time | Area |
|---|---|
| 10.7s | `boot_manager_process_spec.rb` (spawns processes) |
| 9.6s | `archspec_rules_spec.rb` (shells out to `bundle exec archspec` per example group) |
| 8.8s | `serializers/` (5.1s of that in `anti_hallucination_rules_spec.rb`) |
| 6.7s | `registry/` (`skill_source_resolver_spec` 3.1s, `context_provider_client_loopback_spec` 2.1s) |

Everything else is under 2.1s per file. The suite is fast; the two subprocess specs are 36% of the time.

- **Specs written to fill coverage gaps** (a maintenance smell: organized by branch, not by behavior). 2,591 lines in total:
  - `tools/remaining_branches_spec.rb` (589)
  - `tools/tool_formatter_branches_spec.rb` (640)
  - `tools/get_context_branches_spec.rb` (646)
  - `serializers/formatters/sections/section_formatter_branches_spec.rb` (491)
  - `section_formatters_spec2_spec.rb` (225)

  Fold them into the per-class specs over time.
- **Mutation testing:**
  - `Gemfile-mutation` runs `eval_gemfile('Gemfile')` and adds `mutant-rspec ~> 0.17.0`.
  - It is wired into CI as `.github/workflows/mutation.yml`: on PRs to main and on workflow_dispatch, Ruby 3.3, `continue-on-error: true` (advisory only).
  - It covers 13 hand-listed subjects (Registry ×5, 4 tools, `SearchCode::Validator`, `ViewFileAnalyzer`, `ExclusionHelper`, `CodexSerializer`).
  - The CLI passes `--fail-fast`, which contradicts `.mutant.yml` `fail_fast: false`. The run stops at the first surviving mutant, so the "Mutation score" summary step reports a truncated run, not a score.
  - `.mutant.yml` claims a ">80% target" that nothing enforces.
- **Other CI gates** (`ci.yml`): parallel_rspec on a Ruby × Rails matrix, rubocop, reek (`rake quality:reek`), archspec, a perf job (`rspec --tag perf`), a docs job and a release workflow. All look wired. `release.yml` uses sequential `rspec`.

---

## Open assumptions

- I treated `ProtocolError`, `ResponseTooLargeError`, `Service*` and `AssistantFormatsPreference` as private API. If downstream users rescue or subclass them, defer the deletion to 6.0 with a deprecation.
- I did not run the full suite, and did not run rubocop on `spec/`. Slow-spec timings come from the persisted status files of the last parallel run.
- `perf.rake` crashing in a host app is inferred from its `require_relative '../../spec/support/perf_baseline'` and the gemspec excluding `spec/`. I did not run it inside a host app.

---

## Top 10 tech-debt removals (ranked by value / effort)

| # | Removal | Effort | Risk | Notes |
|---|---|---|---|---|
| 1 | **Move `lib/tasks/*.rake` to `rakelib/`** (F1) | S | Low | Stops the 5 dev tasks leaking into host apps. Update the `Rakefile` glob, the `zeitwerk.rake` lib path and 2 rake specs. |
| 2 | **Allowlist `spec.files` in the gemspec** (F2) | S | Low | Stops shipping docs, dot-configs, Archspec, repomix, server.json and AI instruction files. Check with `gem build && tar tf`. |
| 3 | **Delete `AssistantFormatsPreference`**, its spec, the Archspec entry and `docs/archive/review-workflow-report.md` | S | Low | Zero callers. About 82 lines plus the spec. |
| 4 | **Finish the skunk removal and drop `rubocop-rails-omakase`** (Gemfile, Gemfile-mutation.lock, COVERAGE/CONTRIBUTING/port-registry docs); reconsider the reek pin | S | Low | Leftovers from today's half-done commit. |
| 5 | **Remove dead flags `semantic_introspector_enabled` / `semantic_context_depth`** and fix the GUIDE (F3) | S | Low-Med | Users may set them, so keep warning no-op writers until 6.0. |
| 6 | **De-duplicate convention labels and the gem key fallback** (F6) | S | Low | One `ConventionLabels` module. Drop `:notable`/`:detected` and their 4 specs. |
| 7 | **Fix doc drift:** GEMINI.md (27→28, `non_ar_models`, `.codex/`), add GEMINI.md to `doc_parity_spec`, document `:regulated`, fix "six sub-objects", the Archspec tools comment and the `bridge_for` desc | S | Low | Guard GEMINI.md so it can't drift again. |
| 8 | **Single `Registry.load_manifest`** for the 7 loaders (F4), then thin `resources.rb` (F8) | M | Low-Med | Unifies the error contract and removes unreachable rescues. Lets you drop the ModuleLength exemption. |
| 9 | **Replace `Service`/`Result`/`ServiceErrors` with a local value object in `IncrementalIndexer`** (F5); also drop `ProtocolError`/`ResponseTooLargeError` | M | Med | Public constants: do it in 6.0, or mark `@api private` first. About 220 lines plus specs. |
| 10 | **6.0 legacy purge:** `legacy_agent_files` flag, `LegacyAgentFiles`, `RulesSerializer`/`RulesOrchestrator`/6 `Rules*` collaborators/rules header+footer, `CodexSupportSerializer`, the `.cursorrules`/`.devinrules`/`.codex` map entries, legacy registry paths | L | Med | 681 lines in lib plus their specs. Breaks users with the flag on, so ship it in 6.0 with an UPGRADING entry. Afterwards, collapse the provider header/footer classes (F11). |

**Next refactor steps, in order:** do 1, 2, 3, 4, 7 together (one hygiene PR, about 1-2 h). Then 5 and 6 (one PR, about 1 h). Then 8 (half a day). Schedule 9, 10 and F7 (moving `safe_config_files` into core) for the 6.0 branch.
