# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    module Schema
      class StaticStructureSqlParser
        # Attaches +CREATE [UNIQUE] INDEX+ statements to already-parsed tables.
        #
        # Input: one top-level line at a time through {#parse?}. Output: an
        # +{ name:, columns: [first column], unique: }+ entry pushed onto the named
        # table's +:indexes+ in the shared tables hash. Functional/expression indexes
        # and indexes on unknown or skipped tables are matched but not recorded.
        #
        # @api private
        class IndexParser
          # Regex matching a +CREATE INDEX+ statement. Captures +UNIQUE+, the index
          # name, the target table and the raw parenthesised column list; only the
          # first simple column is kept. Free-spacing (+x+) only to fit the line
          # limit; the pattern has no literal spaces.
          INDEX_LINE = /
            \ACREATE\s+(UNIQUE\s+)?INDEX\s+(?:CONCURRENTLY\s+)?(?:IF\s+NOT\s+EXISTS\s+)?"?(\w+)"?
            \s+ON\s+(?:[\w"]+\.)?"?([A-Za-z_]\w*)"?\s+(?:USING\s+\w+\s+)?\(([^)]+)\)
          /x

          # @param tables [Hash{String => Hash}] the parser's tables hash, mutated in place
          def initialize(tables)
            @tables = tables
          end

          # Adds an index entry (+{ name:, columns: [first column], unique: }+) to
          # the matching table. No-ops when the table is not present in +@tables+.
          #
          # @param line [String]
          # @return [Boolean] +true+ if the line matched
          # :reek:FeatureEnvy -- reads the captures of its own regex match
          # :reek:NilCheck -- an absent UNIQUE capture is nil; a missing table is skipped
          # :reek:TooManyStatements -- match, build and append one index entry
          def parse?(line)
            match = INDEX_LINE.match(line)
            return false unless match

            column = first_index_column(match[4])
            entry = { name: match[2], columns: [column], unique: !match[1].nil? }
            @tables[match[3]]&.dig(:indexes)&.push(entry) if column
            true
          end

          private

          # Extracts the first column identifier from an index's parenthesised
          # column list. Keeps plain and opclass-qualified columns
          # (+col varchar_pattern_ops+ → +col+) but returns +nil+ for functional
          # or expression indexes (+lower(email)+) so they are skipped rather than
          # mis-attributed to the function name.
          #
          # @param columns [String] raw text between the index parentheses
          # @return [String, nil]
          def first_index_column(columns)
            first = columns.split(',').first&.strip
            return nil if first.nil? || first.include?('(')

            first.slice(/[A-Za-z_]\w*/)
          end
        end
        private_constant :IndexParser
      end
    end
  end
end
