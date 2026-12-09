# frozen_string_literal: true

# Measures what rails-ai-bridge generates for the reference apps and how long it takes.
# Dev-only (script/eval/ is not packaged). No network, no LLM calls.
#
#   ruby script/eval/measure.rb                          # this checkout's gem
#   ruby script/eval/measure.rb --gem /path/to/v5.5.0 --gem .   # side-by-side columns
#   ruby script/eval/measure.rb --out report.md --runs 5
#
# Each app is copied to a temp dir per run, so the reference apps are never written.
# Set REFERENCE_APP_PATH to add a real app; its section reports only aggregate numbers.

require 'etc'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

module Eval
  class Measure
    ROOT = File.expand_path('../..', __dir__)
    CHILD = File.join(__dir__, 'child.rb')
    PRESETS = %w[standard full].freeze
    MODES = %w[introspect generate].freeze
    COPY_EXCLUDES = %w[.git node_modules tmp log vendor/bundle storage coverage].freeze

    # Session-start file sets; .ai-context.json belongs to none (not auto-loaded).
    ASSISTANT_SETS = {
      'claude' => [/\ACLAUDE\.md\z/, %r{\A\.claude/rules/}],
      'codex' => [/\AAGENTS\.md\z/],
      'copilot' => [%r{\A\.github/copilot-instructions\.md\z}, %r{\A\.github/instructions/}],
      'cursor' => [/\A\.cursorrules\z/, %r{\A\.cursor/rules/}],
      'gemini' => [/\AGEMINI\.md\z/],
      'devin' => [/\A\.devinrules\z/, %r{\A\.devin/rules/}],
      '(.ai-context.json, not auto-loaded)' => [/\A\.ai-context\.json\z/]
    }.freeze

    def initialize(gems:, runs:, apps:)
      @gems = gems.map { |path| File.expand_path(path) }
      @runs = runs
      @apps = apps
    end

    def apps_table
      table = {
        'spec/internal' => { src: File.join(ROOT, 'spec/internal'), kind: 'combustion',
                             env: { 'BUNDLE_GEMFILE' => File.join(ROOT, 'Gemfile'), 'RAILS_ENV' => 'test' } },
        'examples/demo_app' => { src: File.join(ROOT, 'examples/demo_app'), kind: 'rails',
                                 env: { 'BUNDLE_GEMFILE' => File.join(ROOT, 'examples/demo_app/Gemfile') } }
      }
      real = ENV.fetch('REFERENCE_APP_PATH', nil)
      if real && !real.empty?
        real = File.expand_path(real)
        table['reference app (private)'] = { src: real, kind: 'rails', private: true,
                                             env: { 'BUNDLE_GEMFILE' => File.join(real, 'Gemfile') } }
      end
      table.select { |name, _| @apps.nil? || @apps.any? { |want| name.include?(want) } }
    end

    def run
      @results = apps_table.to_h do |name, app|
        per_gem = @gems.to_h do |gem|
          per_preset = PRESETS.to_h do |preset|
            per_mode = MODES.to_h { |mode| [mode, Array.new(@runs) { |i| child(app, mode, preset, gem, i) }] }
            [preset, per_mode]
          end
          [gem, per_preset]
        end
        [name, app.merge(results: per_gem)]
      end
      self
    end

    def child(app, mode, preset, gem, index)
      warn "  #{mode} #{preset} run #{index + 1} (#{gem_label(gem)})"
      Dir.mktmpdir('rab-eval-') do |tmp|
        copy = File.join(tmp, 'app')
        # --copy-links: copy link targets, so generate_context writes cannot follow a link out of the copy.
        system('rsync', '-a', '--copy-links', *COPY_EXCLUDES.flat_map { |dir| ['--exclude', "/#{dir}"] }, "#{app[:src]}/", "#{copy}/", exception: true)
        out, err, status = Open3.capture3(app[:env], RbConfig.ruby, CHILD, mode, app[:kind], copy, preset, File.join(gem, 'lib'))
        line = out.lines.grep(/\AEVAL_JSON /).last
        unless status.success? && line
          # A private app's stderr can name its models and paths; report only the exit status.
          warn(app[:private] ? "(stderr suppressed for private app; exit #{status.exitstatus})" : err.lines.last(15).join)
          abort "child failed: #{mode} #{preset} #{gem_label(gem)}"
        end
        JSON.parse(line.delete_prefix('EVAL_JSON '), symbolize_names: true)
      end
    end

    def gem_label(gem)
      @gem_labels ||= {}
      @gem_labels[gem] ||= begin
        out, status = Open3.capture2('git', '-C', gem, 'describe', '--tags', '--always', '--dirty')
        status.success? ? out.strip : File.basename(gem)
      end
    end

    def report
      first = @results.values.first[:results].values.first['standard']['introspect'].first
      lines = ['# rails-ai-bridge context measurements', '']
      lines << "- Gem checkouts: #{@gems.map { |gem| "`#{gem_label(gem)}`" }.join(', ')}"
      lines << "- Ruby #{first[:ruby]}, Rails #{first[:rails]}, #{machine}"
      lines << "- #{@runs} fresh processes per cell; times are the median (min-max) of the timed call only, boot excluded"
      lines << '- Tokens are approx: bytes / 4. No tokenizer is used.'
      @results.each { |name, app| lines.concat(app_section(name, app)) }
      "#{lines.join("\n")}\n"
    end

    # Median of an ascending, non-empty list; also used by scale.rb.
    # @param sorted [Array<Numeric>]
    def self.median(sorted)
      mid = sorted.size / 2
      sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0
    end

    private

    def machine
      cpu = `sysctl -n machdep.cpu.brand_string 2>/dev/null`.strip
      cpu = RbConfig::CONFIG['host_cpu'] if cpu.empty?
      "#{cpu}, #{Etc.nprocessors} cores, #{RbConfig::CONFIG['host_os']}"
    end

    def app_section(name, app)
      results = app[:results]
      headers = @gems.map { |gem| gem_label(gem) }
      lines = ['', "## #{name}", '']
      counts = results.values.map { |presets| presets['full']['introspect'].first[:model_count] }.uniq
      lines << "Models (AR, from `:full` introspect): #{counts.join(' / ')}"
      lines << ''
      lines << "| metric | #{headers.join(' | ')} |"
      lines << "|---|#{'---|' * headers.size}"
      PRESETS.product(MODES).each do |preset, mode|
        cells = results.values.map { |presets| timing(presets[preset][mode]) }
        lines << "| cold `#{mode == 'generate' ? 'generate_context' : 'introspect'}` :#{preset} (s) | #{cells.join(' | ')} |"
      end
      lines.concat(set_table(results, headers))
      lines.concat(file_table(results, headers)) unless app[:private]
      lines
    end

    def timing(samples)
      times = samples.map { |sample| sample[:seconds] }.sort
      format('%<median>.3f (%<min>.3f-%<max>.3f)', median: self.class.median(times), min: times.first, max: times.last)
    end

    def files_for(presets, preset)
      presets[preset]['generate'].first[:files]
    end

    def set_table(results, headers)
      lines = ['', 'Session-start load per assistant file set (files / lines / approx tokens):', '']
      lines << "| set | preset | #{headers.join(' | ')} |"
      lines << "|---|---|#{'---|' * headers.size}"
      ASSISTANT_SETS.each do |set, patterns|
        PRESETS.each do |preset|
          cells = results.values.map do |presets|
            files = files_for(presets, preset).select { |file| patterns.any? { |re| re.match?(file[:path]) } }
            "#{files.size} / #{files.sum { |f| f[:lines] }} / #{files.sum { |f| f[:bytes] } / 4}"
          end
          lines << "| #{set} | :#{preset} | #{cells.join(' | ')} |"
        end
      end
      lines
    end

    def file_table(results, headers)
      lines = ['', 'Generated files, `:standard` (lines / bytes / approx tokens):', '']
      lines << "| file | #{headers.join(' | ')} |"
      lines << "|---|#{'---|' * headers.size}"
      by_gem = results.values.map { |presets| files_for(presets, 'standard').to_h { |file| [file[:path], file] } }
      by_gem.flat_map(&:keys).uniq.sort.each do |path|
        cells = by_gem.map { |files| (file = files[path]) ? "#{file[:lines]} / #{file[:bytes]} / #{file[:bytes] / 4}" : '-' }
        lines << "| `#{path}` | #{cells.join(' | ')} |"
      end
      lines
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { gems: [], runs: 3, apps: nil, out: nil }
  OptionParser.new do |opts|
    opts.banner = 'usage: ruby script/eval/measure.rb [options]'
    opts.on('--gem DIR', 'gem checkout to measure (repeatable; default: this checkout)') { |dir| options[:gems] << dir }
    opts.on('--runs N', Integer, 'fresh processes per cell (default 3)') { |n| options[:runs] = n }
    opts.on('--apps LIST', Array, 'substring filter, e.g. internal,demo') { |list| options[:apps] = list }
    opts.on('--out FILE', 'also write the markdown report here') { |file| options[:out] = file }
  end.parse!
  abort '--runs must be at least 1' if options[:runs] < 1
  options[:gems] << Eval::Measure::ROOT if options[:gems].empty?

  markdown = Eval::Measure.new(gems: options[:gems], runs: options[:runs], apps: options[:apps]).run.report
  puts markdown
  File.write(options[:out], markdown) if options[:out]
end
