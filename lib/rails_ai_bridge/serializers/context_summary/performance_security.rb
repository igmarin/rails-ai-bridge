# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module ContextSummary
      # Baseline performance and security guidance shared by compact serializers.
      module PerformanceSecurity
        extend self # rubocop:disable Style/ModuleFunction -- public methods must stay public when ContextSummary extends this module

        # Short, copy-pastable baseline for compact serializers (performance, drift, MCP exposure).
        #
        # @return [Array<String>] markdown lines (including heading)
        def compact_performance_security_section
          [
            '## Performance & security (baseline)',
            '- Large or hot tables: mind indexes and N+1s; use `includes`, batching, and bounded queries — validate with `rails_get_schema` and real load patterns.',
            '- Treat generated context as snapshots that can drift; prefer `rails_*` MCP tools for authoritative structure when in doubt.',
            '- Merge team-specific rules (performance, auth, compliance) into these files or companion rules — generated output is generic.',
            '- MCP is read-only but exposes app structure; avoid exposing the HTTP transport on untrusted networks.'
          ]
        end
      end
      private_constant :PerformanceSecurity
    end
  end
end
