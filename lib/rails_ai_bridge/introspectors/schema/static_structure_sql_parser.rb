# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    module Schema
      # Parses a +db/structure.sql+ file as plain text, without a live database
      # connection. This is the +schema_format = :sql+ counterpart to
      # {StaticSchemaParser}: apps that keep their schema as SQL (common on
      # Postgres, where +schema.rb+ cannot represent partitions, views,
      # extensions, or custom SQL) have no +db/schema.rb+ to fall back to in
      # offline environments (CI, Claude Code, agent contexts).
      #
      # Each instance is single-use: construct it with the file content and a
      # configuration object, call {#call}, and discard. No mutable state
      # escapes the instance.
      #
      # == Supported DDL (pg_dump / structure.sql form)
      #
      # * +CREATE TABLE [IF NOT EXISTS] [schema.]name (+ — opens a table context
      # * +<name> <type> ...+ — a column line inside the table body; the leading
      #   identifier is the column and the remainder (minus +NOT NULL+/+DEFAULT+)
      #   is the SQL type. Table-level constraint lines (+CONSTRAINT+,
      #   +PRIMARY KEY+, +FOREIGN KEY+, …) are skipped.
      # * +);+ — closes the current table context
      # * +) PARTITION BY method+ / a following +PARTITION BY+ line — marks the
      #   just-closed table as a partitioned parent (+partitioned+, +partition_by+)
      # * +CREATE TABLE [IF NOT EXISTS] [schema.]child PARTITION OF [schema.]parent+
      #   (pg_dump form, no column list) — expands a partition child with
      #   +partition_of+ / +partition_bound+ and inherited parent columns
      # * +) PARTITION OF parent+ / a following +PARTITION OF+ line — attaches
      #   the parent reference to a child that repeated its column list
      # * +FOR VALUES ...+ / +DEFAULT+ — records the partition bound on the
      #   pending child (RANGE / LIST / HASH / default)
      # * +CREATE [UNIQUE] INDEX name ON [schema.]table USING method (cols)+ —
      #   adds an index entry (first simple column) to the named table.
      #   Functional/expression indexes (e.g. +lower(email)+) are skipped.
      # * +ALTER TABLE [ONLY] table ADD CONSTRAINT ... FOREIGN KEY (col)
      #   REFERENCES ref_table (pk)+ — adds a foreign-key entry to +table+
      #   (pg_dump emits these in a separate constraints section).
      #
      # Unlike {StaticSchemaParser} (whose +schema.rb+ static form leaves foreign
      # keys empty), +structure.sql+ spells foreign keys out as parseable DDL, so
      # this parser populates them offline — matching what the live
      # {SchemaIntrospector} path reports.
      #
      # Internal Rails tables (+ar_internal_metadata+, +schema_migrations+) and
      # any table matching {Config::Introspection#excluded_tables} are silently
      # skipped.
      #
      # Module boundaries (collaborators live in +static_structure_sql_parser/+ and reopen this class):
      # - {ColumnParser} turns a table-body line into a +{ name:, type: }+ column.
      # - {IndexParser} attaches +CREATE INDEX+ statements to parsed tables.
      # - {ForeignKeyParser} attaches +ALTER TABLE ... FOREIGN KEY+ constraints.
      # - {PartitionTracker} records partition parents, children and bounds across lines.
      #
      # This class keeps line dispatch, the +CREATE TABLE+ body context, table
      # skipping, the result hash and the error wrapping.
      #
      # @example
      #   content = File.read("db/structure.sql")
      #   result  = StaticStructureSqlParser.new(content: content, config: RailsAiBridge.configuration).call
      #   # => { adapter: "static_parse", source: :static, tables: { ... }, total_tables: N, note: "..." }
      #
      # @see RailsAiBridge::Introspectors::SchemaIntrospector
      # @see RailsAiBridge::Introspectors::Schema::StaticSchemaParser
      class StaticStructureSqlParser
        # Regex matching a +CREATE TABLE+ declaration, tolerating +IF NOT EXISTS+,
        # a schema qualifier (+public.+), and optional quoting of either part.
        # Requires an opening paren so +CREATE TABLE … PARTITION OF …+ (no
        # column list) is handled by {PartitionTracker::PARTITION_OF_LINE} instead.
        TABLE_LINE = /\ACREATE TABLE (?:IF NOT EXISTS\s+)?(?:[\w"]+\.)?"?([A-Za-z_]\w*)"?\s*\(/

        # Regex matching the end of a table body (+);+ at column zero).
        TABLE_END_LINE = /\A\)/

        # Rails-managed tables that must never appear in introspection output.
        INTERNAL_TABLES = %w[ar_internal_metadata schema_migrations].freeze

        # Public here before the collaborators were split out (#406); kept as aliases.
        COLUMN_LINE = ColumnParser::COLUMN_LINE
        CONSTRAINT_KEYWORDS = ColumnParser::CONSTRAINT_KEYWORDS
        INDEX_LINE = IndexParser::INDEX_LINE
        ALTER_TABLE_LINE = ForeignKeyParser::ALTER_TABLE_LINE
        FOREIGN_KEY_LINE = ForeignKeyParser::FOREIGN_KEY_LINE
        ON_DELETE = ForeignKeyParser::ON_DELETE
        ON_UPDATE = ForeignKeyParser::ON_UPDATE
        PARTITION_OF_LINE = PartitionTracker::PARTITION_OF_LINE
        PARTITION_OF_CLAUSE = PartitionTracker::PARTITION_OF_CLAUSE
        PARTITION_BY_CLAUSE = PartitionTracker::PARTITION_BY_CLAUSE

        # @param content [String] full text of +db/structure.sql+
        # @param config  [RailsAiBridge::Config::Introspection, RailsAiBridge::Configuration]
        #   any object that responds to +#excluded_table?+
        def initialize(content:, config:)
          @content       = content
          @config        = config
          @tables        = {}
          @current_table = nil
          @in_table      = false
          @partitions    = PartitionTracker.new(@tables)
          @indexes       = IndexParser.new(@tables)
          @foreign_keys  = ForeignKeyParser.new(@tables)
        end

        # Parse the structure.sql content and return the tables hash. Never
        # raises — malformed or non-UTF-8 input is caught and reported as an
        # error hash, per the introspector contract.
        #
        # @return [Hash{Symbol => Object}] with keys +:adapter+, +:source+ (+:static+),
        #   +:tables+, +:total_tables+, and +:note+; or +{ error: }+ on failure
        def call
          @content.each_line { |line| parse_line(line) }

          {
            adapter: 'static_parse',
            source: :static,
            tables: @tables,
            total_tables: @tables.size,
            note: 'Parsed from db/structure.sql (no DB connection)'
          }
        rescue StandardError => error
          { error: "Failed to parse db/structure.sql: #{error.message}" }
        end

        private

        # Dispatches a single line to the table-body handler or the top-level
        # (create/index/alter/foreign-key) handlers.
        #
        # @param line [String]
        # @return [void]
        def parse_line(line)
          return parse_body_line(line) if @in_table
          return if parse_partition_of_line?(line)
          return if parse_table_line?(line)
          return if @partitions.followup?(line)
          return if @indexes.parse?(line)

          @foreign_keys.parse?(line)
        end

        # Opens a table context on a +CREATE TABLE+ line. Sets +@current_table+
        # to +nil+ for skipped tables while still tracking that we are inside a
        # body, so the closing +);+ is honoured.
        #
        # @param line [String]
        # @return [Boolean] +true+ if the line matched
        def parse_table_line?(line)
          match = TABLE_LINE.match(line)
          return false unless match

          name = match[1]
          @in_table = true
          @partitions.reset
          @current_table = skip_table?(name) ? nil : name
          @tables[@current_table] = empty_table_entry if @current_table
          true
        end

        # Expands a pg_dump partition child (+CREATE TABLE child PARTITION OF
        # parent+ with no column list) as a table entry referencing its parent.
        #
        # @param line [String]
        # @return [Boolean] +true+ if the line matched
        # :reek:TooManyStatements -- match, reset pending state, then register unless skipped
        def parse_partition_of_line?(line)
          match = PartitionTracker::PARTITION_OF_LINE.match(line)
          return false unless match

          name = match[1]
          @partitions.reset
          @partitions.register_child(name, empty_table_entry, parent: match[2], rest: match[3].to_s) unless skip_table?(name)
          true
        end

        # Handles a line while inside a table body: either the closing paren or a
        # column definition (constraint lines are ignored). A close without a
        # trailing semicolon (pg_dump parent / column-list child) waits for a
        # following +PARTITION BY+ / +PARTITION OF+ line.
        #
        # @param line [String]
        # @return [void]
        def parse_body_line(line)
          if TABLE_END_LINE.match?(line)
            close_table_body(line)
            return
          end

          parse_column_line(line) if @current_table
        end

        # Closes the current table body and hands the closing line to the
        # partition tracker, which applies any clause on the same line.
        #
        # @param line [String]
        # @return [void]
        def close_table_body(line)
          table = @current_table
          @in_table = false
          @current_table = nil
          @partitions.close_body(table, line) if table
        end

        # Appends a column to the current table unless the line is a table-level
        # constraint.
        #
        # @param line [String]
        # @return [void]
        def parse_column_line(line)
          column = ColumnParser.parse(line)
          @tables[@current_table][:columns] << column if column
        end

        # @return [Hash] empty table payload matching the live introspector shape
        def empty_table_entry
          { columns: [], indexes: [], foreign_keys: [] }
        end

        # @param name [String]
        # @return [Boolean] +true+ when +name+ is internal or excluded by config
        def skip_table?(name)
          INTERNAL_TABLES.any? { |t| name.start_with?(t) } ||
            @config.excluded_table?(name)
        end
      end
    end
  end
end
