# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    module Schema
      # Parses a +db/schema.rb+ file as plain text, without a live database
      # connection.
      #
      # Each instance is single-use: construct it with the file content and a
      # configuration object, call {#call}, and discard. No mutable state
      # escapes the instance.
      #
      # == Supported schema DSL lines
      #
      # * +create_table "name"+ — opens a table context
      # * +t.<type> "name"+ — adds a column to the current table
      # * +t.index ["col", ...], name: "...", unique: true+ — adds an index entry
      #   (all columns, name, uniqueness, +where+ predicate) to the current table; this is how
      #   Rails 5+ dumps indexes. Expression indexes (+t.index "lower(...)"+)
      #   are skipped.
      # * +add_index "table", "col"+ or +add_index "table", ["col"]+ — adds an
      #   index entry to the named table (older dumps)
      #
      # Internal Rails tables (+ar_internal_metadata+, +schema_migrations+) and
      # any table matching {Config::Introspection#excluded_tables} are silently
      # skipped.
      #
      # @example
      #   content = File.read("db/schema.rb")
      #   result  = StaticSchemaParser.new(content: content, config: RailsAiBridge.configuration).call
      #   # => { adapter: "static_parse", source: :static, tables: { ... }, total_tables: N, note: "..." }
      #
      # @see RailsAiBridge::Introspectors::SchemaIntrospector
      class StaticSchemaParser
        # Regex matching a +create_table+ declaration line.
        TABLE_LINE   = /create_table\s+"(\w+)"/

        # Regex matching a column definition inside a table block (+t.<type> "name"+).
        COLUMN_LINE  = /t\.(\w+)\s+"(\w+)"/

        # Regex matching an +add_index+ statement (bare or array column form).
        # Only the first column is captured for multi-column indexes — sufficient
        # for context output but not a complete representation.
        INDEX_LINE   = /add_index\s+"(\w+)",\s+\[?"(\w+)"/

        # Regex matching an index declared inside a table block
        # (+t.index ["col", ...]+), the form +schema.rb+ uses since Rails 5.
        # Captures the column list and the rest of the line (options).
        INLINE_INDEX_LINE = /\A\s*t\.index\s+\[(?<columns>[^\]]*)\](?<options>.*)/

        # Rails-managed tables that must never appear in introspection output.
        INTERNAL_TABLES = %w[ar_internal_metadata schema_migrations].freeze

        # @param content [String] full text of +db/schema.rb+
        # @param config  [RailsAiBridge::Config::Introspection, RailsAiBridge::Configuration]
        #   any object that responds to +#excluded_table?+
        def initialize(content:, config:)
          @content       = content
          @config        = config
          @tables        = {}
          @current_table = nil
        end

        # Parse the schema content and return the tables hash.
        #
        # @return [Hash{Symbol => Object}] with keys +:adapter+, +:source+ (+:static+),
        #   +:tables+, +:total_tables+, and +:note+
        def call
          @content.each_line do |line|
            parse_table_line?(line) || parse_column_line?(line) ||
              parse_inline_index_line?(line) || parse_index_line?(line)
          end

          {
            adapter: 'static_parse',
            source: :static,
            tables: @tables,
            total_tables: @tables.size,
            note: 'Parsed from db/schema.rb (no DB connection)'
          }
        end

        private

        # Detects a +create_table+ line and opens a new table context.
        # Sets +@current_table+ to +nil+ when the table should be skipped.
        #
        # @param line [String]
        # @return [Boolean] +true+ if the line matched
        def parse_table_line?(line)
          match = TABLE_LINE.match(line)
          return false unless match

          name = match[1]
          @current_table = skip_table?(name) ? nil : name
          @tables[@current_table] = { columns: [], indexes: [], foreign_keys: [] } if @current_table
          true
        end

        # Detects a column definition and appends it to the current table.
        # No-ops when there is no active table context.
        #
        # @param line [String]
        # @return [Boolean] +true+ if the line matched
        def parse_column_line?(line)
          return false unless @current_table

          match = COLUMN_LINE.match(line)
          return false unless match

          @tables[@current_table][:columns] << { name: match[2], type: match[1] }
          true
        end

        # Detects a +t.index [...]+ line and appends an index entry to the
        # current table. No-ops when there is no active table context.
        #
        # @param line [String]
        # @return [Boolean] +true+ if the line matched
        def parse_inline_index_line?(line)
          match = @current_table && INLINE_INDEX_LINE.match(line)
          return false unless match

          add_inline_index(match)
          true
        end

        # Appends an index entry shaped like the live introspector's
        # (+:name+, +:columns+, +:unique+, +:where+; +:name+ and +:where+
        # omitted when absent). Options are read as +key: value+ pairs, a
        # quoted value taken whole, so text inside a +where:+ predicate is
        # never read as an option.
        #
        # @param match [MatchData] a {INLINE_INDEX_LINE} match
        # @return [void]
        def add_inline_index(match)
          options = match[:options].scan(/(\w+):\s*("(?:\\.|[^"\\])*"|[^,]+)/).to_h
          @tables[@current_table][:indexes] << {
            name: string_value(options['name']),
            columns: match[:columns].scan(/"([^"]+)"/).flatten,
            unique: options['unique'].to_s.strip == 'true',
            where: string_value(options['where'])
          }.compact
        end

        # Decodes a double-quoted value as the schema dumper wrote it with
        # +String#inspect+ (+\t+, +\"+, +\u{...}+, ...), without evaluating
        # it. +String#undump+ rejects the non-ASCII characters +inspect+ leaves
        # as is, so those are escaped first.
        #
        # @param literal [String, nil] the quoted value, or +nil+ when the option is absent
        # @return [String, nil] the decoded string, or +nil+ when +literal+ is not a quoted string
        # :reek:FeatureEnvy -- a pure decoder of its argument, kept next to its only caller
        # :reek:UtilityFunction -- same reason
        def string_value(literal)
          literal = literal&.strip
          return unless literal&.start_with?('"')

          literal.gsub(/[^[:ascii:]]/) { |char| format('\\u{%x}', char.ord) }.undump
        rescue RuntimeError
          literal[1...-1]
        end

        # Detects an +add_index+ statement and appends an index entry to the
        # matching table. No-ops when the table is not present in +@tables+.
        #
        # @param line [String]
        # @return [Boolean] +true+ if the line matched
        def parse_index_line?(line)
          match = INDEX_LINE.match(line)
          return false unless match

          @tables[match[1]]&.dig(:indexes)&.push({ columns: match[2] })
          true
        end

        # Returns +true+ when +name+ is an internal Rails table or is excluded
        # by the current configuration.
        #
        # @param name [String]
        # @return [Boolean]
        def skip_table?(name)
          INTERNAL_TABLES.any? { |t| name.start_with?(t) } ||
            @config.excluded_table?(name)
        end
      end
    end
  end
end
