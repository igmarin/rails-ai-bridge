# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    module ModelSemanticEnrichment
      # Per-introspection-run memo for "similar models" lookups.
      #
      # Every app model shares ancestors such as +ApplicationRecord+ and
      # +Object+, whose descendants are every model (or every class). Doing
      # that lookup, plus an exclusion check on each returned name, once per
      # model made enrichment quadratic in model count. This object computes
      # each ancestor chain's sorted, non-excluded sibling list once and runs
      # each name's exclusion check once, so the per-model work is constant.
      #
      # Build one per run (never on the process-wide {RubydexAdapter}, which
      # outlives reindexing).
      class RelatedModels
        LIMIT = 10

        # @param adapter [RubydexAdapter]
        # @param excluded [#call] +name -> Boolean+ exclusion predicate
        def initialize(adapter, excluded:)
          @adapter = adapter
          @excluded = excluded
          @siblings_by_chain = {}
          @excluded_by_name = {}
        end

        # @param name [String] model class name
        # @return [Array<String>, nil] up to {LIMIT} related names, sorted; +nil+ when none
        def call(name)
          # +name+ can occupy at most one of the first LIMIT + 1 sibling slots,
          # so those slots plus the model's own subclasses hold the full answer.
          candidates = siblings(name).first(LIMIT + 1) | allowed_sorted(@adapter.descendants(name))
          result = (candidates - [name]).sort.first(LIMIT)
          result.empty? ? nil : result
        end

        private

        # Sorted, non-excluded descendants of +name+'s ancestors, memoized by
        # ancestor chain (every model under +ApplicationRecord+ shares one).
        #
        # @param name [String]
        # @return [Array<String>]
        def siblings(name)
          chain = @adapter.ancestors(name) - [name]
          @siblings_by_chain[chain] ||= allowed_sorted(chain.flat_map { |ancestor| @adapter.descendants(ancestor) })
        end

        # @param names [Array<String>]
        # @return [Array<String>]
        def allowed_sorted(names)
          names.uniq.reject { |related| excluded?(related) }.sort
        end

        # @param related [String]
        # @return [Boolean]
        def excluded?(related)
          @excluded_by_name.fetch(related) { @excluded_by_name[related] = @excluded.call(related) }
        end
      end
    end
  end
end
