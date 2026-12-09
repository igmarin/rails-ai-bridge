# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

module RailsAiBridge
  class Doctor
    # Compares the context files generation would write (all formats and split
    # rules, per the current configuration) with the files on disk, without
    # touching them. Backs +rails ai:bridge:check+.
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
    #   result.stale   #=> ["CLAUDE.md"]
    #   result.missing #=> [".cursor/rules/rails-models.mdc"]
    class StaleContextFiles
      # ISO 8601 plus the +"%Y-%m-%d %H:%M:%S %Z"+ index mtimes of the :full
      # code_intelligence section (rebuilding an index must not mark files stale).
      TIMESTAMP = /\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?: ?(?:Z|[+-]\d{2}:?\d{2}|[A-Z]{2,5}))?/
      TIMESTAMP_MASK = '<timestamp>'

      # Paths relative to the output directory.
      Result = Data.define(:stale, :missing) do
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
      end

      # @return [Result]
      def call
        Dir.mktmpdir('rails-ai-bridge-check-') do |tmp|
          generate_into(tmp)
          compare(tmp, @config.output_dir_for(@app))
        end
      end

      private

      # @param tmp [String]
      # @return [void]
      def generate_into(tmp)
        previous = @config.output_dir
        seed_mcp_config(tmp)
        @config.output_dir = tmp
        RailsAiBridge.generate_context(@app, format: :all, split_rules: true, on_conflict: :overwrite)
      ensure
        @config.output_dir = previous
      end

      # Generation reads +.mcp.json+ from the output dir (+omit_tool_table_with_mcp+), so the
      # temp dir must see the real one. The copy is byte-identical to the original, so it never
      # shows up as stale.
      #
      # @param tmp [String]
      # @return [void]
      def seed_mcp_config(tmp)
        name = Serializers::ContextLayout::MCP_CONFIG_FILE
        source = File.join(@config.output_dir_for(@app), name)
        FileUtils.cp(source, File.join(tmp, name)) if File.file?(source)
      end

      # @param tmp [String] directory holding the freshly generated files
      # @param root [String] directory holding the files on disk
      # @return [Result]
      def compare(tmp, root)
        missing, present = self.class.files_under(tmp).partition { |relative| !File.file?(File.join(root, relative)) }
        Result.new(stale: present.reject { |relative| same?(relative, tmp, root) }, missing: missing)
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
