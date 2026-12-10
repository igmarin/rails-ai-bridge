# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module Formatters::Sections
      # Renders the App Conventions & Architecture section.
      #
      # @see Formatters::Providers::SectionFormatter
      class ConventionsFormatter < SectionFormatter
        section :conventions

        include ActiveSupport::Deprecation::DeprecatedConstantAccessor

        # @deprecated Use {ConventionLabels::ARCHITECTURE}. Removed in 6.0.
        deprecate_constant :ARCH_LABELS, 'RailsAiBridge::ConventionLabels::ARCHITECTURE',
                           deprecator: RailsAiBridge.deprecator
        # @deprecated Use {ConventionLabels::PATTERNS}. Removed in 6.0.
        deprecate_constant :PATTERN_LABELS, 'RailsAiBridge::ConventionLabels::PATTERNS',
                           deprecator: RailsAiBridge.deprecator

        private

        def render(data)
          config_files = ContextSummary.safe_config_files(data[:config_files])
          return unless data[:architecture]&.any? || data[:patterns]&.any? ||
                        data[:directory_structure]&.any? || config_files.any?

          lines = ['## App Conventions & Architecture', '']

          # Architecture
          if data[:architecture]&.any?
            lines << '### Architecture'
            data[:architecture].each { |a| lines << "- #{ConventionLabels.architecture(a)}" }
          end

          # Patterns
          if data[:patterns]&.any?
            lines << '' << '### Detected patterns'
            data[:patterns].each { |p| lines << "- #{ConventionLabels.pattern(p)}" }
          end

          # Directory structure
          if data[:directory_structure]&.any?
            lines << '' << '### Directory structure'
            data[:directory_structure].sort_by { |k, _| k }.each do |dir, count|
              lines << "- `#{dir}/` → #{count} files"
            end
          end

          # Config files
          if config_files.any?
            lines << '' << '### Config files present'
            config_files.each { |f| lines << "- `#{f}`" }
          end

          lines.join("\n")
        end
      end
    end
  end
end
