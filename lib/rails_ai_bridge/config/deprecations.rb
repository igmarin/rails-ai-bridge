# frozen_string_literal: true

module RailsAiBridge
  module Config
    # Runtime deprecation notices for options a host sets that are removed in 6.0.
    #
    # Notices go through {RailsAiBridge.deprecator}, so the host's
    # +config.active_support.deprecation+ setting decides whether they log, raise, or stay silent.
    # Internal-only code slated for removal is marked with YARD +@deprecated+ instead.
    module Deprecations
      # Notice for a user-chosen +:devin+ format key.
      DEVIN_FORMAT = 'The :devin format (.devin/rules/) is deprecated and will be removed in rails-ai-bridge 6.0. ' \
                     'Devin also reads AGENTS.md, which the :codex format writes.'

      # Notice for turning on +config.legacy_agent_files+.
      LEGACY_AGENT_FILES = 'config.legacy_agent_files is deprecated and will be removed in rails-ai-bridge 6.0, ' \
                           'together with .cursorrules, .devinrules and .codex/README.md, which their assistants do not read.'

      class << self
        # Warns when +formats+ names the +:devin+ format.
        #
        # @param formats [Symbol, String, Array<Symbol, String>]
        # @return [void]
        def warn_if_devin(formats)
          return unless Array(formats).any? { |fmt| fmt.to_s == 'devin' }

          RailsAiBridge.deprecator.warn(DEVIN_FORMAT)
        end

        # Warns when a single format asked for by name is +:devin+ (+rails ai:bridge:devin+, direct
        # calls). Format lists are ignored: they come from install profiles, which pick Devin on the
        # user's behalf.
        #
        # @param format [Object] the +format:+ option of {RailsAiBridge.generate_context}
        # @return [void]
        def warn_if_named_devin(format)
          warn_if_devin(format) if format.is_a?(Symbol)
        end

        # Warns that the legacy agent files option is on.
        #
        # @return [void]
        def warn_legacy_agent_files
          RailsAiBridge.deprecator.warn(LEGACY_AGENT_FILES)
        end
      end
    end
  end
end
