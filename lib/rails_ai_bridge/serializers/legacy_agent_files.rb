# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    # Deprecated assistant files that are no longer written unless +config.output.legacy_agent_files+ is on.
    #
    # Cursor reads +.cursor/rules/+ and +AGENTS.md+, Devin does not read +.devinrules+, and Codex reads only
    # +AGENTS.md+. The split-rules directories of the Cursor and Devin formats are still written; only their
    # single main file is skipped. For Codex, only the +.codex/README.md+ split output is skipped.
    module LegacyAgentFiles
      MAIN_FORMATS = %i[cursor devin].freeze
      SPLIT_FORMATS = %i[codex].freeze

      # Backs the deprecated +WARN_MUTEX+ name (5.5.0 API); nothing locks it any more.
      LEGACY_WARN_MUTEX = Mutex.new
      private_constant :LEGACY_WARN_MUTEX

      include ActiveSupport::Deprecation::DeprecatedConstantAccessor

      # @deprecated Removed in 6.0. The notice text is {Config::Deprecations::LEGACY_AGENT_FILES}.
      deprecate_constant :WARNING, 'RailsAiBridge::Config::Deprecations::LEGACY_AGENT_FILES',
                         deprecator: RailsAiBridge.deprecator
      # @deprecated Removed in 6.0; unused.
      deprecate_constant :WARN_MUTEX, 'RailsAiBridge::Serializers::LegacyAgentFiles::LEGACY_WARN_MUTEX',
                         deprecator: RailsAiBridge.deprecator,
                         message: 'RailsAiBridge::Serializers::LegacyAgentFiles::WARN_MUTEX is deprecated and ' \
                                  'unused; it will be removed in rails-ai-bridge 6.0.'

      # The deprecation notice comes from {Config::Deprecations} when the flag is set; nothing here warns.
      class << self
        # @param fmt [Symbol] format key
        # @return [Boolean] +true+ when the format's main file is deprecated output and the flag is off
        def skip_main?(fmt) = skipped?(fmt, MAIN_FORMATS)

        # @param fmt [Symbol] format key
        # @return [Boolean] +true+ when the format's split-rules output is deprecated and the flag is off
        def skip_split?(fmt) = skipped?(fmt, SPLIT_FORMATS)

        # @deprecated No-op since 5.6: {Config::Deprecations} warns when the flag is set. Removed in 6.0.
        # @param _formats [Array<Symbol>] ignored
        # @return [void]
        def warn_once(_formats)
          RailsAiBridge.deprecator.warn('LegacyAgentFiles.warn_once is deprecated and does nothing; ' \
                                        'it will be removed in rails-ai-bridge 6.0.')
        end

        # @deprecated No-op since 5.6 (there is no memo to clear). Removed in 6.0.
        # @return [void]
        def reset_warning!
          RailsAiBridge.deprecator.warn('LegacyAgentFiles.reset_warning! is deprecated and does nothing; ' \
                                        'it will be removed in rails-ai-bridge 6.0.')
        end

        private

        def enabled?
          RailsAiBridge.configuration.legacy_agent_files
        end

        def skipped?(fmt, legacy_formats)
          legacy_formats.include?(fmt) && !enabled?
        end
      end
    end
  end
end
