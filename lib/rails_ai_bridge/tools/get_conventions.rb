# frozen_string_literal: true

module RailsAiBridge
  module Tools
    # MCP tool exposing detected architecture, patterns, directory layout, and config files.
    class GetConventions < BaseTool
      tool_name 'rails_get_conventions'
      description 'Detect architectural patterns and conventions used in this Rails app. Returns architecture style, design patterns, ' \
                  'directory structure, and config files present. Use it before adding a new kind of class. ' \
                  'These are detected patterns, not rules the project has written down.'

      input_schema(properties: {})

      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      # @param _server_context [Object, nil] reserved for MCP transport metadata (unused)
      # @return [MCP::Tool::Response] markdown convention summary or an error message
      def self.call(_server_context: nil)
        conventions = cached_section(:conventions)
        return text_response('Convention detection not available. Add :conventions to introspectors.') unless conventions
        return text_response("Convention detection failed: #{conventions[:error]}") if conventions[:error]

        formatter = ResponseFormatter.new(conventions)
        text_response(formatter.format)
      end

      # @private
      # Formats +:conventions+ introspection hash as markdown for {GetConventions}.
      class ResponseFormatter
        def initialize(conventions)
          @conventions = conventions
        end

        def format
          lines = ['# App Conventions & Architecture', '']

          # Architecture
          if @conventions[:architecture]&.any?
            lines << '## Architecture'
            @conventions[:architecture].each { |a| lines << "- #{humanize_arch(a)}" }
          end

          # Patterns
          if @conventions[:patterns]&.any?
            lines << '' << '## Detected patterns'
            @conventions[:patterns].each { |p| lines << "- #{humanize_pattern(p)}" }
          end

          # Directory structure
          if @conventions[:directory_structure]&.any?
            lines << '' << '## Directory structure'
            @conventions[:directory_structure].sort_by { |k, _| k }.each do |dir, count|
              lines << "- `#{dir}/` → #{count} files"
            end
          end

          # Config files
          config_files = Serializers::ContextSummary.safe_config_files(@conventions[:config_files])
          if config_files.any?
            lines << '' << '## Config files present'
            config_files.each { |f| lines << "- `#{f}`" }
          end

          lines.join("\n")
        end

        # Kept for compatibility; the table lives in {ConventionLabels::ARCHITECTURE}.
        ARCH_LABELS = ConventionLabels::ARCHITECTURE

        # Kept for compatibility; the table lives in {ConventionLabels::PATTERNS}.
        PATTERN_LABELS = ConventionLabels::PATTERNS

        private

        def humanize_arch(key)
          ConventionLabels.architecture(key)
        end

        def humanize_pattern(key)
          ConventionLabels.pattern(key)
        end
      end
    end
  end
end
