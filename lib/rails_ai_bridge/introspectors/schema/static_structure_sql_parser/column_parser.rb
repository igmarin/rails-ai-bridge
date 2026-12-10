# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    module Schema
      class StaticStructureSqlParser
        # Turns one line inside a +CREATE TABLE+ body into a column entry.
        #
        # Input: a raw body line such as +"    email character varying NOT NULL,"+.
        # Output: +{ name:, type: }+ with the bare SQL type, or +nil+ for table-level
        # constraint lines (+CONSTRAINT+, +PRIMARY KEY+, …) and lines that are not columns.
        #
        # @api private
        module ColumnParser
          module_function

          # Regex matching a column definition inside a table body: leading
          # whitespace, an identifier (optionally quoted), then the type/modifiers.
          COLUMN_LINE = /\A\s+"?([A-Za-z_]\w*)"?\s+(.+)/

          # Table-level constraint keywords that share a column line's shape but
          # are not columns.
          CONSTRAINT_KEYWORDS = %w[CONSTRAINT PRIMARY FOREIGN UNIQUE CHECK EXCLUDE LIKE DEFERRABLE].freeze

          # @param line [String]
          # @return [Hash, nil] +{ name:, type: }+, or +nil+ when the line is not a column
          def parse(line)
            match = COLUMN_LINE.match(line)
            return unless match
            return if constraint_keyword?(match[1])

            { name: match[1], type: normalize_type(match[2]) }
          end

          # Strips a trailing comma and the +DEFAULT ...+ / +NOT NULL+ / +NULL+
          # modifiers to leave the bare SQL type.
          #
          # @param raw [String] everything after the column name
          # @return [String] the SQL type (e.g. +"character varying"+, +"bigint"+)
          def normalize_type(raw)
            raw.strip
               .sub(/,\s*\z/, '')
               .sub(/\s+DEFAULT\b.*\z/i, '')
               .sub(/\s+NOT\s+NULL\s*\z/i, '')
               .sub(/\s+NULL\s*\z/i, '')
               .strip
          end

          # @param name [String]
          # @return [Boolean] +true+ when +name+ is a table-level constraint keyword
          def constraint_keyword?(name)
            CONSTRAINT_KEYWORDS.include?(name.upcase)
          end
        end
        private_constant :ColumnParser
      end
    end
  end
end
