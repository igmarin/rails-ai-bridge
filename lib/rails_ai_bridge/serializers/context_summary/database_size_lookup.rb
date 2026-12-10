# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module ContextSummary
      # Table size buckets, delegated to {RailsAiBridge::DatabaseSize}.
      module DatabaseSizeLookup
        extend self # rubocop:disable Style/ModuleFunction -- public methods must stay public when ContextSummary extends this module

        # Human-oriented approximate table size bucket for optional database stats.
        #
        # @param row_count [Integer, nil] approximate rows
        # @return [String, nil] +small+, +medium+, +large+, +hot+, or nil
        def database_size_bucket(row_count)
          DatabaseSize.bucket(row_count)
        end

        # Optional size bucket for a table from +context[:database_stats]+.
        #
        # @param context [Hash] full introspection hash
        # @param table_name [String, nil]
        # @return [String, nil]
        def database_size_bucket_for_table(context, table_name)
          DatabaseSize.bucket_for_table(context, table_name)
        end
      end
      private_constant :DatabaseSizeLookup
    end
  end
end
