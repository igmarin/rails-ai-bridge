# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    module Schema
      class StaticStructureSqlParser
        # Reads pg_dump's constraints section: an +ALTER TABLE [ONLY] table+ line
        # followed by +ADD CONSTRAINT ... FOREIGN KEY (col) REFERENCES ref (pk)+.
        #
        # Input: one top-level line at a time through {#parse?}. Output: foreign-key
        # entries (+from_table+, +to_table+, +column+, +primary_key+, +on_delete+,
        # +on_update+) pushed onto the target table's +:foreign_keys+ in the shared
        # tables hash. Remembers the last +ALTER TABLE+ target between lines.
        #
        # @api private
        class ForeignKeyParser
          # Regex matching an +ALTER TABLE [ONLY] [schema.]table+ statement, which
          # in pg_dump precedes an +ADD CONSTRAINT+ line. Captures the target table.
          ALTER_TABLE_LINE = /\AALTER TABLE (?:ONLY\s+)?(?:[\w"]+\.)?"?([A-Za-z_]\w*)"?/

          # Regex matching an +ADD CONSTRAINT ... FOREIGN KEY (cols) REFERENCES
          # [schema.]ref_table (pk)+ clause. Captures local columns, referenced
          # table, and referenced columns.
          FOREIGN_KEY_LINE = /FOREIGN KEY\s*\(([^)]+)\)\s*REFERENCES\s+(?:[\w"]+\.)?"?([A-Za-z_]\w*)"?\s*\(([^)]+)\)/

          # Regex matching an +ON DELETE <action>+ clause on a foreign-key line.
          ON_DELETE = /ON DELETE ([A-Z ]+?)(?=\s+ON UPDATE|\s+(?:NOT\s+)?(?:DEFERRABLE|VALID)|[,;)]|\z)/i

          # Regex matching an +ON UPDATE <action>+ clause on a foreign-key line.
          ON_UPDATE = /ON UPDATE ([A-Z ]+?)(?=\s+(?:NOT\s+)?(?:DEFERRABLE|VALID)|[,;)]|\z)/i

          # @param tables [Hash{String => Hash}] the parser's tables hash, mutated in place
          def initialize(tables)
            @tables = tables
            @alter_target = nil
          end

          # @param line [String]
          # @return [Boolean] +true+ if the line was an +ALTER TABLE+ or foreign-key line
          def parse?(line)
            parse_alter_table_line?(line) || parse_foreign_key_line?(line)
          end

          private

          # Records the target table of an +ALTER TABLE+ statement so a following
          # +ADD CONSTRAINT ... FOREIGN KEY+ line can attach to it. Sets
          # +@alter_target+ to +nil+ for skipped/unknown tables.
          #
          # @param line [String]
          # @return [Boolean] +true+ if the line matched
          def parse_alter_table_line?(line)
            match = ALTER_TABLE_LINE.match(line)
            return false unless match

            @alter_target = @tables.key?(match[1]) ? match[1] : nil
            true
          end

          # Appends a foreign-key entry to the current +@alter_target+ table. Mirrors
          # the live introspector's shape (+from_table+, +to_table+, +column+,
          # +primary_key+, +on_delete+, +on_update+), keeping the first column of a
          # composite key for parity with index handling. No-ops without a target.
          #
          # @param line [String]
          # @return [Boolean] +true+ if the line matched
          def parse_foreign_key_line?(line)
            match = FOREIGN_KEY_LINE.match(line)
            return false unless match
            return true unless @alter_target

            @tables[@alter_target][:foreign_keys] << {
              from_table: @alter_target,
              to_table: match[2],
              column: first_identifier(match[1]),
              primary_key: first_identifier(match[3]),
              on_delete: fk_action(line, ON_DELETE),
              on_update: fk_action(line, ON_UPDATE)
            }.compact
            true
          end

          # Returns the first identifier from a (possibly composite) column list.
          #
          # @param columns [String] comma-separated column list
          # @return [String, nil]
          def first_identifier(columns)
            columns.split(',').first&.slice(/[A-Za-z_]\w*/)
          end

          # Extracts a normalized foreign-key referential action (e.g. +CASCADE+,
          # +SET NULL+) from a line, or +nil+ when the clause is absent.
          #
          # @param line [String]
          # @param pattern [Regexp] {ON_DELETE} or {ON_UPDATE}
          # @return [String, nil]
          def fk_action(line, pattern)
            match = pattern.match(line)
            match && match[1].strip.squeeze(' ').upcase
          end
        end
        private_constant :ForeignKeyParser
      end
    end
  end
end
