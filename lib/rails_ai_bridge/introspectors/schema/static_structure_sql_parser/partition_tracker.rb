# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    module Schema
      class StaticStructureSqlParser
        # Records PostgreSQL declarative partitioning on already-parsed tables.
        #
        # Marks parents with +partitioned+ / +partition_by+ and children with
        # +partition_of+ / +partition_bound+. pg_dump often splits one statement over
        # several lines (+)+, then +PARTITION BY ...;+ or +FOR VALUES ...;+), so this
        # class remembers which table is waiting for its partition clause between
        # lines. The parser calls {#reset}, {#register_child}, {#close_body} and
        # {#followup?} at the points where that pending table starts or ends.
        #
        # @api private
        class PartitionTracker
          # Regex matching a pg_dump partition child: +CREATE TABLE child
          # PARTITION OF parent+ with no column list. Captures child, parent, and
          # any trailing bound clause on the same line.
          PARTITION_OF_LINE = /\ACREATE TABLE (?:IF NOT EXISTS\s+)?(?:[\w"]+\.)?"?([A-Za-z_]\w*)"?\s+PARTITION OF\s+(?:[\w"]+\.)?"?([A-Za-z_]\w*)"?\s*(.*)/i

          # Regex matching a standalone +PARTITION OF parent+ clause (emitted after
          # a child that repeated its column list).
          PARTITION_OF_CLAUSE = /\APARTITION OF\s+(?:[\w"]+\.)?"?([A-Za-z_]\w*)"?\s*(.*)/i

          # Regex matching a +PARTITION BY method+ clause on a parent table.
          PARTITION_BY_CLAUSE = /\APARTITION BY\s+(.+)/i

          # @param tables [Hash{String => Hash}] the parser's tables hash, mutated in place
          def initialize(tables)
            @tables = tables
            @pending_partition = nil
          end

          # Forgets the table waiting for a partition clause.
          #
          # @return [void]
          def reset
            @pending_partition = nil
          end

          # Records a partition child and copies the parent's columns when the
          # child declaration has no column list.
          #
          # @param name [String]
          # @param entry [Hash] empty table payload for the child
          # @param parent [String]
          # @param rest [String] remainder of the CREATE line (bound and/or +;+)
          # @return [void]
          # :reek:LongParameterList -- the three CREATE-line captures plus the parser's fresh entry
          def register_child(name, entry, parent:, rest:)
            @tables[name] = entry.merge(
              columns: inherit_columns(parent),
              partition_of: parent
            )
            apply_partition_bound(name, extract_partition_bound(rest))
            @pending_partition = name unless rest.include?(';')
          end

          # Applies any partition clause that shares the closing parenthesis line
          # of +table+'s body. A close without a trailing semicolon waits for a
          # following +PARTITION BY+ / +PARTITION OF+ line.
          #
          # @param table [String]
          # @param line [String] the closing +)+ line
          # @return [void]
          def close_body(table, line)
            remainder = line.sub(/\A\)\s*/, '')
            apply_inline_partition_clause(table, remainder) unless remainder.empty?
            @pending_partition = table if line.exclude?(';')
          end

          # Consumes a line that continues a just-closed or just-declared
          # partition statement: +PARTITION BY+, +PARTITION OF+, or the bound
          # (+FOR VALUES …+ / +DEFAULT+). Clears the pending target when the
          # line is unrelated.
          #
          # @param line [String]
          # @return [Boolean] +true+ if the line was consumed as a follow-up
          def followup?(line)
            return false unless @pending_partition

            stripped = line.strip
            return true if stripped.empty?

            if (match = PARTITION_OF_CLAUSE.match(stripped))
              apply_partition_of(@pending_partition, match[1], match[2].to_s)
              @pending_partition = nil if stripped.include?(';')
              return true
            end

            if (match = PARTITION_BY_CLAUSE.match(stripped))
              apply_partition_by(@pending_partition, match[1])
              @pending_partition = nil
              return true
            end

            bound = extract_partition_bound(stripped)
            if bound
              apply_partition_bound(@pending_partition, bound)
              @pending_partition = nil
              return true
            end

            @pending_partition = nil
            false
          end

          private

          # Attaches +PARTITION OF+ / +PARTITION BY+ written on the same line as
          # the closing +)+.
          #
          # @param table [String]
          # @param remainder [String] text after the closing parenthesis
          # @return [void]
          def apply_inline_partition_clause(table, remainder)
            stripped = remainder.strip
            if (match = PARTITION_OF_CLAUSE.match(stripped))
              apply_partition_of(table, match[1], match[2].to_s)
            elsif (match = PARTITION_BY_CLAUSE.match(stripped))
              apply_partition_by(table, match[1])
            end
          end

          # Marks +table+ as a partition of +parent+ without replacing columns
          # already parsed from an inline column list.
          #
          # @param table [String]
          # @param parent [String]
          # @param rest [String]
          # @return [void]
          def apply_partition_of(table, parent, rest)
            entry = @tables[table]
            return unless entry

            entry[:partition_of] = parent
            apply_partition_bound(table, extract_partition_bound(rest))
            @pending_partition = table unless rest.include?(';')
          end

          # Marks +table+ as a partitioned parent.
          #
          # @param table [String]
          # @param method [String] raw +PARTITION BY+ argument (e.g. +RANGE (col)+)
          # @return [void]
          def apply_partition_by(table, method)
            entry = @tables[table]
            return unless entry

            entry[:partitioned] = true
            entry[:partition_by] = method.sub(/;\s*\z/, '').strip
          end

          # @param table [String]
          # @param bound [String, nil]
          # @return [void]
          def apply_partition_bound(table, bound)
            return if bound.blank?

            @tables[table][:partition_bound] = bound if @tables[table]
          end

          # Strips a trailing semicolon and keeps +FOR VALUES …+ / +DEFAULT+.
          #
          # @param text [String]
          # @return [String, nil]
          def extract_partition_bound(text)
            cleaned = text.to_s.sub(/;\s*\z/, '').strip
            return nil if cleaned.empty?
            return cleaned if cleaned.match?(/\A(?:FOR VALUES\b|DEFAULT\b)/i)

            nil
          end

          # @param parent [String]
          # @return [Array<Hash>] a copy of the parent's columns, or +[]+
          def inherit_columns(parent)
            columns = @tables.dig(parent, :columns)
            return [] unless columns

            columns.map(&:dup)
          end
        end
        private_constant :PartitionTracker
      end
    end
  end
end
