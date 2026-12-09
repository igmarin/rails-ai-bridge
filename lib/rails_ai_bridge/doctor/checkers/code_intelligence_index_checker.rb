# frozen_string_literal: true

module RailsAiBridge
  class Doctor
    module Checkers
      # Reports whether the optional CodeGraph (+.codegraph/+) and Graphify
      # (+graphify-out/graph.json+) indexes used by +rails_explain_symbol+ are
      # present and newer than the +git HEAD+ commit. Absent indexes and apps
      # outside git pass: both tools are optional.
      class CodeIntelligenceIndexChecker < BaseChecker
        NAME = 'Code intelligence index'
        STATUS_LABELS = { fresh: 'fresh', stale: 'older than HEAD',
                          unknown: 'freshness unknown (no git HEAD)' }.freeze

        # @return [Doctor::Check] +:warn+ when a present index predates HEAD; +:pass+ otherwise
        def call
          self.class.result_for(present_statuses)
        end

        # @param statuses [Hash{Symbol => Symbol}] status of each present index
        # @return [Doctor::Check]
        def self.result_for(statuses)
          stale = statuses.select { |_name, status| status == :stale }.keys
          Doctor::Check.new(name: NAME, status: stale.empty? ? :pass : :warn,
                            message: describe(statuses), fix: reindex_fix(stale))
        end

        # @param statuses [Hash{Symbol => Symbol}]
        # @return [String] e.g. "codegraph: fresh; graphify: older than HEAD"
        def self.describe(statuses)
          return 'No .codegraph/ or graphify-out/ index (optional)' if statuses.empty?

          statuses.map { |name, status| "#{name}: #{STATUS_LABELS.fetch(status)}" }.join('; ')
        end

        # @param stale [Array<Symbol>] stale index names
        # @return [String, nil] re-index commands, or +nil+ when nothing is stale
        def self.reindex_fix(stale)
          return if stale.empty?

          "Re-index with #{stale.map { |name| "`#{Introspectors::IndexFreshness.reindex_command(name)}`" }.join(' and ')}"
        end

        private

        # @return [Hash{Symbol => Symbol}] status of each index that exists
        def present_statuses
          freshness = Introspectors::IndexFreshness.new(app.root)
          Introspectors::IndexFreshness::INDEXES.keys.index_with { |name| freshness.status(name) }
                                                .reject { |_name, status| status == :absent }
        end
      end
    end
  end
end
