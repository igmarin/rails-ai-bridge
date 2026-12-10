# frozen_string_literal: true

require 'fileutils'

unless defined?(ASSISTANT_TABLE)
  ASSISTANT_TABLE = <<~TABLE
    AI Assistant       Bridge File                           Command
    --                 --                                    --
    Claude Code        CLAUDE.md + .claude/rules/            rails ai:bridge:claude
    OpenAI Codex       AGENTS.md                             rails ai:bridge:codex
    Cursor             .cursor/rules/                        rails ai:bridge:cursor
    Devin              .devin/rules/                         rails ai:bridge:devin
    GitHub Copilot     .github/copilot-instructions.md       rails ai:bridge:copilot
    JSON (generic)     .ai-context.json                      rails ai:bridge:json
    Gemini             GEMINI.md                             rails ai:bridge:gemini
  TABLE
end

module RailsAiBridge
  # Guarded: specs (and some hosts) load this file more than once.
  STATUS_ICONS = { pass: '✅', warn: '⚠️ ', fail: '❌' }.freeze unless defined?(STATUS_ICONS)

  # Helper methods for Rake tasks — extracted here to avoid polluting global Object.
  module RakeHelpers
    TRUTHY_ENV_VALUES = %w[1 true yes y].freeze unless defined?(TRUTHY_ENV_VALUES)

    # Prints the result hash from +generate_context+ to stdout.
    #
    # @param result [Hash{Symbol => Array<String>}] keys +:written+ and +:skipped+
    # @return [void]
    def self.print_result(result)
      result[:written].each { |f| puts "  ✅ #{f}" }
      result[:skipped].each { |f| puts "  ⏭️  #{f} (unchanged)" }
    end

    # Overrides the context mode from the +CONTEXT_MODE+ env var if set.
    #
    # @return [void]
    def self.apply_context_mode_override
      return unless ENV['CONTEXT_MODE']

      mode = ENV['CONTEXT_MODE'].to_sym
      RailsAiBridge.configuration.context_mode = mode
      puts "📐 Context mode: #{mode}"
    end

    # Overrides managed-region output from the +MERGE+ env var when it is set.
    # +MERGE=1+ confines generated content to a marked block in each markdown provider
    # file, preserving hand-authored prose around it. +MERGE=0+ forces whole-file writes
    # even when the initializer turns managed regions on.
    #
    # @return [void]
    def self.apply_managed_region_override
      return unless ENV.key?('MERGE')

      enabled = TRUTHY_ENV_VALUES.include?(ENV['MERGE'].to_s.downcase.strip)
      RailsAiBridge.configuration.managed_region = enabled
      puts enabled ? '🧩 Managed region: on (hand-authored content preserved)' : '🧩 Managed region: off (files rewritten in full)'
    end

    # Returns :prompt when CONFIRM is one of "1", "true", "yes", "y" so rake tasks
    # ask before overwriting changed files. CONFIRM=0 or CONFIRM=false stays silent.
    # Resolves the conflict strategy from the +CONFIRM+ env var.
    #
    # @return [:prompt, :overwrite] +:prompt+ when CONFIRM is truthy, +:overwrite+ otherwise
    def self.conflict_strategy
      TRUTHY_ENV_VALUES.include?(ENV['CONFIRM'].to_s.downcase.strip) ? :prompt : :overwrite
    end

    # Runs pre-generation diagnostic checks when +CHECK+ env var is truthy.
    # Aborts the task if any check fails.
    #
    # @return [void]
    def self.run_pre_generation_checks
      return unless TRUTHY_ENV_VALUES.include?(ENV['CHECK'].to_s.downcase.strip)

      puts '🩺 Running pre-generation diagnostic checks (CHECK=1)...'
      result = RailsAiBridge::Doctor.new.run
      failed_checks = result[:checks].select { |c| c.status == :fail }

      if failed_checks.any?
        puts '❌ Diagnostics failed! Cannot regenerate bridge files.'
        failed_checks.each do |check|
          puts "  ❌ #{check.name}: #{check.message}"
          puts "     Fix: #{check.fix}" if check.fix
        end
        abort 'Pre-generation checks failed.'
      else
        puts '✅ Diagnostics passed. Proceeding with file generation...'
      end
    end
  end
end

namespace :ai do
  desc 'Generate AI bridge files (CLAUDE.md, AGENTS.md, GEMINI.md, .cursor/rules/, .devin/rules/, .github/copilot-instructions.md)'
  task bridge: :environment do
    require 'rails_ai_bridge'

    RailsAiBridge::RakeHelpers.apply_context_mode_override
    RailsAiBridge::RakeHelpers.apply_managed_region_override
    RailsAiBridge::RakeHelpers.run_pre_generation_checks

    puts "🔍 Introspecting #{Rails.application.class.module_parent_name}..."

    puts '📝 Writing bridge files...'
    result = RailsAiBridge.generate_context(
      format: :all, split_rules: true,
      on_conflict: RailsAiBridge::RakeHelpers.conflict_strategy
    )

    RailsAiBridge::RakeHelpers.print_result(result)
    puts ''
    puts 'Done! Your AI assistants now understand your Rails app.'
    puts 'Commit these files so your whole team benefits.'
    puts ''
    puts ASSISTANT_TABLE
  end

  desc 'Generate AI bridge output in a specific format (claude, codex, cursor, devin, copilot, json)'
  task :bridge_for, [:format] => :environment do |_t, args|
    require 'rails_ai_bridge'

    RailsAiBridge::RakeHelpers.apply_context_mode_override
    RailsAiBridge::RakeHelpers.apply_managed_region_override
    RailsAiBridge::RakeHelpers.run_pre_generation_checks

    format = (args[:format] || ENV['FORMAT'] || 'claude').to_sym
    puts "🔍 Introspecting #{Rails.application.class.module_parent_name}..."

    puts "📝 Writing #{format} bridge file..."
    result = RailsAiBridge.generate_context(
      format: format, split_rules: true,
      on_conflict: RailsAiBridge::RakeHelpers.conflict_strategy
    )

    RailsAiBridge::RakeHelpers.print_result(result)
  end
end

namespace :ai do
  namespace :bridge do
    { claude: 'CLAUDE.md', codex: 'AGENTS.md', cursor: '.cursor/rules/', devin: '.devin/rules/',
      copilot: '.github/copilot-instructions.md', json: '.ai-context.json', gemini: 'GEMINI.md' }.each do |fmt, file|
      desc "Generate #{file} bridge file"
      task fmt => :environment do
        require 'rails_ai_bridge'

        RailsAiBridge::RakeHelpers.apply_context_mode_override
        RailsAiBridge::RakeHelpers.apply_managed_region_override
        RailsAiBridge::RakeHelpers.run_pre_generation_checks

        puts "🔍 Introspecting #{Rails.application.class.module_parent_name}..."
        puts "📝 Writing #{file}..."
        result = RailsAiBridge.generate_context(
          format: fmt, split_rules: true,
          on_conflict: RailsAiBridge::RakeHelpers.conflict_strategy
        )

        RailsAiBridge::RakeHelpers.print_result(result)
        puts ''
        puts 'Tip: Run `rails ai:bridge` to generate all formats at once.'
      end
    end

    desc 'Exit 1 when AI bridge files are stale or missing; writes nothing (for CI and pre-commit)'
    task check: :environment do
      require 'rails_ai_bridge'

      RailsAiBridge::RakeHelpers.apply_context_mode_override
      RailsAiBridge::RakeHelpers.apply_managed_region_override

      result = RailsAiBridge::Doctor::StaleContextFiles.new.call
      if result.clean?
        puts '✅ AI bridge files are up to date.'
      else
        result.stale.each { |path| puts "  ❌ #{path} (stale)" }
        result.missing.each { |path| puts "  ❌ #{path} (missing)" }
        puts 'Run `rails ai:bridge:refresh` (with the same CONTEXT_MODE/MERGE) and commit the result.'
        exit 1
      end
    end

    desc 'Regenerate only the formats that already have files on disk (the ones ai:bridge:check compares)'
    task refresh: :environment do
      require 'rails_ai_bridge'

      RailsAiBridge::RakeHelpers.apply_context_mode_override
      RailsAiBridge::RakeHelpers.apply_managed_region_override
      RailsAiBridge::RakeHelpers.run_pre_generation_checks

      installed = RailsAiBridge::Doctor::StaleContextFiles.new.call.installed
      puts 'No AI bridge files on disk. Run `rails ai:bridge` or `rails ai:bridge:<format>` first.' if installed.empty?
      installed.group_by(&:last).each do |split_rules, pairs|
        RailsAiBridge::RakeHelpers.print_result(RailsAiBridge.generate_context(
                                                  format: pairs.map(&:first), split_rules: split_rules,
                                                  on_conflict: RailsAiBridge::RakeHelpers.conflict_strategy
                                                ))
      end
    end

    desc 'Generate AI bridge files in full mode (dumps everything)'
    task full: :environment do
      require 'rails_ai_bridge'

      RailsAiBridge::RakeHelpers.apply_context_mode_override
      RailsAiBridge::RakeHelpers.apply_managed_region_override
      RailsAiBridge.configuration.context_mode = :full
      RailsAiBridge::RakeHelpers.run_pre_generation_checks

      puts "🔍 Introspecting #{Rails.application.class.module_parent_name} (full mode)..."
      puts '📝 Writing bridge files...'
      result = RailsAiBridge.generate_context(
        format: :all, split_rules: true,
        on_conflict: RailsAiBridge::RakeHelpers.conflict_strategy
      )

      RailsAiBridge::RakeHelpers.print_result(result)
      puts ''
      puts 'Done! Full bridge files generated (all details included).'
    end
  end
end

namespace :ai do
  desc 'Start the MCP server (stdio transport, for Claude Code / Cursor)'
  task serve: :environment do
    require 'rails_ai_bridge'

    RailsAiBridge.start_mcp_server(transport: :stdio)
  end

  desc 'Start the MCP server with HTTP transport'
  task serve_http: :environment do
    require 'rails_ai_bridge'

    RailsAiBridge.start_mcp_server(transport: :http)
  end
end

namespace :ai do
  desc 'Print introspection summary to stdout (useful for debugging)'
  task inspect: :environment do
    require 'rails_ai_bridge'
    require 'json'

    context = RailsAiBridge.introspect

    puts '=' * 60
    puts " #{context[:app_name]} — AI Context Summary"
    puts '=' * 60
    puts ''
    puts "Rails #{context[:rails_version]} | Ruby #{context[:ruby_version]}"
    puts ''

    puts "📦 Database: #{context[:schema][:total_tables]} tables (#{context[:schema][:adapter]})" if context[:schema] && !context[:schema][:error]

    if (context[:models] && !context[:models].is_a?(Hash)) ||
       (context[:models].is_a?(Hash) && !context[:models][:error])
      puts "🏗️  Models: #{context[:models].size}"
    end

    puts "🛤️  Routes: #{context[:routes][:total_routes]}" if context[:routes] && !context[:routes][:error]

    if context[:jobs]
      puts "⚡ Jobs: #{context[:jobs][:jobs]&.size || 0}"
      puts "📧 Mailers: #{context[:jobs][:mailers]&.size || 0}"
    end

    if context[:conventions]
      arch = context[:conventions][:architecture] || []
      puts "🏛️  Architecture: #{arch.join(', ')}" if arch.any?
    end

    if context[:warnings].present?
      puts ''
      puts '⚠️  Warnings (results may be partial):'
      context[:warnings].each { |warning| puts "  - #{warning}" }
    end

    puts ''
    puts ASSISTANT_TABLE
    puts ''
    puts 'Run `rails ai:bridge` to generate bridge files.'
  end
end

namespace :ai do
  desc 'Watch for changes and auto-regenerate bridge files (requires listen gem)'
  task watch: :environment do
    require 'rails_ai_bridge'

    RailsAiBridge::Watcher.new.start
  end

  desc 'Run diagnostic checks and report AI readiness score'
  task doctor: :environment do
    require 'rails_ai_bridge'

    puts '🩺 Running AI readiness diagnostics...'
    puts ''

    result = RailsAiBridge::Doctor.new(network: ENV['NETWORK'] == '1').run

    result[:checks].each do |check|
      icon = RailsAiBridge::STATUS_ICONS[check.status]
      puts "  #{icon} #{check.name}: #{check.message}"
      puts "     Fix: #{check.fix}" if check.fix
    end

    puts ''
    puts "AI Readiness Score: #{result[:score]}/100"
  end

  desc 'Run diagnostic checks and exit with non-zero status if any check fails'
  task check: :environment do
    require 'rails_ai_bridge'

    puts '🩺 Running AI readiness diagnostics...'
    puts ''

    result = RailsAiBridge::Doctor.new(network: ENV['NETWORK'] == '1').run

    any_failed = false

    result[:checks].each do |check|
      icon = RailsAiBridge::STATUS_ICONS[check.status]
      puts "  #{icon} #{check.name}: #{check.message}"
      puts "     Fix: #{check.fix}" if check.fix
      any_failed ||= (check.status == :fail)
    end

    puts ''
    puts "AI Readiness Score: #{result[:score]}/100"

    if any_failed
      puts '❌ Diagnostics failed! Please fix the errors listed above.'
      exit 1
    else
      puts '✅ Diagnostics passed.'
    end
  end
end

namespace :ai do
  namespace :registry do
    desc 'Generate or update the skill pack lockfile (config/rails_ai_bridge/registry.lock)'
    task lockfile: :environment do
      require 'rails_ai_bridge'

      config = RailsAiBridge.configuration.registry
      RailsAiBridge::Registry.write_lockfile(config)
      puts "📝 Wrote skill pack lockfile to #{config.lockfile_path}"
    end

    desc 'Validate the skill pack registry manifest structure (use before CI or pre-commit)'
    task validate: :environment do
      require 'rails_ai_bridge'

      config = RailsAiBridge.configuration.registry
      path = config.registry_manifest_path

      unless File.exist?(path)
        warn "❌ Registry manifest not found at #{path}"
        warn 'Create one or set config.registry.registry_manifest_path.'
        exit 1
      end

      begin
        data = JSON.parse(File.read(path))
      rescue JSON::ParserError => error
        warn "❌ Registry manifest at #{path} contains invalid JSON: #{error.message}"
        exit 1
      end

      RailsAiBridge::Registry::RegistryManifest.validate!(data)
      pack_count = data.fetch('packs', {}).size
      puts "✅ Registry manifest at #{path} is valid (version: #{data['version'] || 'unspecified'}, packs: #{pack_count})"
    rescue RailsAiBridge::Registry::RegistryManifest::ValidationError => error
      warn "❌ Registry manifest validation failed: #{error.message}"
      exit 1
    end
  end
end

namespace :ai do
  namespace :skills do
    desc 'List all available skills from configured skill packs (rails "ai:skills:list[json]" or FORMAT=json for JSON output)'
    task :list, [:format] => :environment do |_t, args|
      require 'rails_ai_bridge'

      resolver = RailsAiBridge::Registry::RakePresenter.require_resolver!
      presenter = RailsAiBridge::Registry::RakePresenter.new(resolver)
      output_format = (args[:format] || ENV.fetch('FORMAT', nil)).to_s.downcase

      puts output_format == 'json' ? presenter.catalog_json : presenter.skills_table
    end

    desc 'Resolve and print a skill by name (usage: rails "ai:skills:resolve[pack_name,skill_name]")'
    task :resolve, %i[pack name] => :environment do |_t, args|
      require 'rails_ai_bridge'

      pack_arg = args[:pack] || ENV.fetch('PACK', nil)
      name_arg = args[:name] || ENV.fetch('SKILL', nil)

      unless name_arg
        warn 'Usage: rails "ai:skills:resolve[pack_name,skill_name]"'
        warn 'Example: rails "ai:skills:resolve[rails,code-review]"'
        exit 1
      end

      resolver = RailsAiBridge::Registry::RakePresenter.require_resolver!
      output = RailsAiBridge::Registry::RakePresenter.new(resolver)
                                                     .resolve_skill_output(name_arg, requested_pack: pack_arg)
      puts output
      exit 1 if output.start_with?("Skill '#{name_arg}' not found")
    end

    desc 'Clear the local skill pack git cache'
    task clear_cache: :environment do
      require 'rails_ai_bridge'

      raw_dir = RailsAiBridge.configuration.registry.skill_cache_dir.to_s

      abort 'Refusing to clear cache: skill_cache_dir is empty' if raw_dir.strip.empty?

      # Resolve the configured path first with expand_path (handles ~ and relative paths),
      # then abort early if the directory does not exist (realpath would raise).
      expanded = File.expand_path(raw_dir)

      unless Dir.exist?(expanded)
        puts "Cache directory does not exist: #{expanded}"
        exit 0
      end

      # Use realpath to canonicalize the path and follow any symlinks before
      # checking dangerous roots — this prevents a symlink pointing to / or $HOME
      # from bypassing the safety guard.
      begin
        cache_dir = File.realpath(expanded)
      rescue Errno::ENOENT
        abort "Refusing to clear cache: configured path no longer exists: #{expanded}"
      end

      # Guard against misconfigured or symlinked paths that could delete unrelated directories.
      dangerous_roots = [
        File.realpath('/'),
        File.realpath(Dir.pwd),
        File.realpath(Dir.home)
      ].map { |p| p.chomp('/') }

      abort "Refusing to clear cache from unsafe path: #{cache_dir}" if dangerous_roots.include?(cache_dir.chomp('/'))

      packs = Dir.children(cache_dir).select { |entry| File.directory?(File.join(cache_dir, entry)) }
      packs.each { |entry| FileUtils.rm_rf(File.join(cache_dir, entry)) }

      RailsAiBridge::Registry.invalidate_resolver_cache!

      puts "Cleared #{packs.length} cached pack(s) from #{cache_dir}"
    end
  end
end

load File.expand_path('query.rake', __dir__)
