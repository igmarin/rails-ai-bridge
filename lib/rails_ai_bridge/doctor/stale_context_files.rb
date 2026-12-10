# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

module RailsAiBridge
  class Doctor
    # Compares the context files generation would write (all formats and split
    # rules, per the current configuration) with the files on disk, without
    # touching them. Backs +rails ai:bridge:check+.
    #
    # Every generated file that is on disk is compared. A file that is not on disk
    # counts as missing only when its format is installed (see {#installed_formats}):
    # install profiles write some formats only, and nothing records which.
    #
    # Generation runs into a temporary +output_dir+ that is always restored.
    # Timestamps are masked before comparing, because every run embeds
    # the introspection time (+> Generated:+, JSON +generated_at+) and a fresh
    # file is given a new freshness-header time; the source fingerprint and gem
    # version in that header are still compared. With managed regions on, only
    # the region is compared, so hand-written text around it is ignored.
    #
    # @example
    #   result = Doctor::StaleContextFiles.new.call
    #   result.stale     #=> ["CLAUDE.md"]
    #   result.missing   #=> [".cursor/rules/rails-models.mdc"]
    #   result.installed #=> { claude: true, cursor: true }
    class StaleContextFiles
      # ISO 8601 plus the +"%Y-%m-%d %H:%M:%S %Z"+ index mtimes of the :full
      # code_intelligence section (rebuilding an index must not mark files stale).
      TIMESTAMP = /\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?: ?(?:Z|[+-]\d{2}:?\d{2}|[A-Z]{2,5}))?/
      TIMESTAMP_MASK = '<timestamp>'

      # +stale+ and +missing+ are paths relative to the output directory. +installed+ maps each
      # installed format to whether its split rules are installed too, the plan +ai:bridge:refresh+ runs.
      Result = Data.define(:stale, :missing, :installed) do
        # @param stale [Array<String>]
        # @param missing [Array<String>]
        # @param installed [Hash{Symbol => Boolean}]
        def initialize(stale:, missing:, installed: {}) = super

        # @return [Boolean] whether every generated file matches the one on disk
        def clean? = stale.empty? && missing.empty?
      end

      # @param dir [String]
      # @return [Array<String>] sorted relative paths of every file under +dir+
      def self.files_under(dir)
        Dir.glob('**/*', File::FNM_DOTMATCH, base: dir).select { |relative| File.file?(File.join(dir, relative)) }.sort
      end

      # @param app [Rails::Application]
      def initialize(app = AppScope.current_app)
        @app = app
        @config = RailsAiBridge.configuration
        @root = @config.output_dir_for(app)
      end

      # @return [Result]
      def call
        Dir.mktmpdir('rails-ai-bridge-check-') { |tmp| check(tmp) }
      end

      private

      # @param tmp [String] scratch directory
      # @return [Result]
      def check(tmp)
        files = format_files(tmp)
        installed = installed_formats(files)
        compare(File.join(tmp, 'all'), expected_paths(files, installed)).with(installed: installed)
      end

      # :reek:UtilityFunction -- pure lookup over the two hashes {#check} builds
      # @param files [Hash{Symbol => Array(Array<String>, Array<String>)}] from {#format_files}
      # @param installed [Hash{Symbol => Boolean}] from {#installed_formats}
      # @return [Array<String>] the paths of the installed formats, split rules only where installed
      def expected_paths(files, installed)
        installed.flat_map { |fmt, split| files[fmt].first(split ? 2 : 1).flatten }
      end

      # @param dir [String] new directory to generate into
      # @return [Array<String>] paths generation wrote, relative to +dir+
      def generate_into(dir, **)
        previous = @config.output_dir
        seed_mcp_config(dir)
        @config.output_dir = dir
        RailsAiBridge.generate_context(@app, **, on_conflict: :overwrite)
                     .values_at(:written, :skipped).flatten.map { |path| path.delete_prefix("#{dir}/") }
      ensure
        @config.output_dir = previous
      end

      # Which files each format writes, from generating it alone (so layout rules such as
      # +:agents_md+ adding AGENTS.md to +:claude+ are included). Silenced: naming +:devin+ alone
      # would raise its deprecation on every check, which +format: :all+ never does.
      #
      # @param tmp [String]
      # @return [Hash{Symbol => Array(Array<String>, Array<String>)}] main and split-rule paths per format
      def format_files(tmp)
        RailsAiBridge.deprecator.silence do
          Serializers::ContextFileSerializer::FORMAT_MAP.keys.to_h do |fmt|
            main = generate_into(File.join(tmp, "#{fmt}-main"), format: fmt, split_rules: false)
            all = generate_into(File.join(tmp, fmt.to_s), format: fmt, split_rules: true)
            [fmt, [main, all - main]]
          end
        end
      end

      # A format is installed when one of its files is on disk. A file more than one format writes
      # (AGENTS.md under +:agents_md+) is not proof, unless the format writes nothing else.
      # Its split rules are installed when one of them is on disk, not counting split rules of a
      # format the layout adds (+.codex/README.md+ next to +:claude+): those belong to that format.
      #
      # @param files [Hash{Symbol => Array(Array<String>, Array<String>)}] from {#format_files}
      # @return [Hash{Symbol => Boolean}] installed format => split rules installed
      def installed_formats(files)
        shared = files.values.flatten.tally.select { |_path, writers| writers > 1 }.keys
        files.each_with_object({}) do |(fmt, (main, split)), installed|
          paths = main + split
          installed[fmt] = on_disk?(split - added_split(fmt, files)) if on_disk?((paths - shared).presence || paths)
        end
      end

      # @param fmt [Symbol]
      # @param files [Hash{Symbol => Array(Array<String>, Array<String>)}] from {#format_files}
      # @return [Array<String>] split-rule paths of the formats the layout adds when +fmt+ is generated
      def added_split(fmt, files)
        files.values_at(*Serializers::ContextLayout.formats_for([fmt], @config) - [fmt]).flat_map(&:last)
      end

      # @param paths [Array<String>] paths relative to the output directory
      # @return [Boolean] whether any of them is on disk
      def on_disk?(paths)
        paths.any? { |relative| File.file?(File.join(@root, relative)) }
      end

      # Generation reads +.mcp.json+ from the output dir (+omit_tool_table_with_mcp+), so the
      # temp dir must see the real one. Generation does not list it, so it is never compared.
      #
      # @param tmp [String] directory to create and seed
      # @return [void]
      def seed_mcp_config(tmp)
        FileUtils.mkdir_p(tmp)
        name = Serializers::ContextLayout::MCP_CONFIG_FILE
        source = File.join(@root, name)
        FileUtils.cp(source, File.join(tmp, name)) if File.file?(source)
      end

      # Every generated file on disk is compared; only files of installed formats can be missing.
      #
      # @param tmp [String] directory to generate every format into
      # @param expected [Array<String>] paths the installed formats must have on disk
      # @return [Result]
      def compare(tmp, expected)
        absent, present = generate_into(tmp, format: :all, split_rules: true).sort.partition { |relative| !on_disk?([relative]) }
        Result.new(stale: present.reject { |relative| same?(relative, tmp, @root) }, missing: absent & expected)
      end

      # @param relative [String] path relative to both directories
      # @param dirs [Array<String>] the generated and on-disk directories
      # @return [Boolean] whether both copies match after {#normalize}
      def same?(relative, *dirs)
        dirs.map { |dir| normalize(File.read(File.join(dir, relative))) }.uniq.one?
      end

      # @param content [String]
      # @return [String] the gem-owned payload with timestamps masked
      def normalize(content)
        payload = @config.managed_region ? Serializers::ManagedRegion.generated_payload(content) : content
        payload.gsub(TIMESTAMP, TIMESTAMP_MASK)
      end
    end
  end
end
