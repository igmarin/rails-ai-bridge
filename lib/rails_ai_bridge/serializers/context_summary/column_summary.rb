# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module ContextSummary
      # Column selection and migration recency for compact model lines.
      module ColumnSummary
        extend self

        # Column names excluded from compact model output — primary key, timestamps, and
        # foreign keys (matched via +_id+ suffix separately).
        HOUSEKEEPING_COLUMNS = %w[id created_at updated_at].freeze

        # Top non-housekeeping columns for a model's table.
        # Excludes primary key (+id+), timestamps (+created_at+, +updated_at+), and
        # foreign key columns (names ending in +_id+). Returns at most 3 columns.
        #
        # @param table_data [Hash, nil] entry from +context[:schema][:tables][table_name]+;
        #   must have a +:columns+ key with an array of +{ name:, type: }+ hashes.
        # @return [Array<Hash>] up to 3 column hashes with +:name+ and +:type+ keys
        def top_columns(table_data)
          return [] unless table_data.is_a?(Hash)

          columns = Array(table_data[:columns])

          columns
            .select { |column| displayable_column?(column) }
            .first(3)
            .map { |column| { name: column[:name], type: column[:type] } }
        end

        # Returns true when any migration within the last 30 days references +table_name+.
        # Migration recency is derived from the YYYYMMDDHHMMSS timestamp prefix in
        # +:version+. The table match is based on common Rails migration filename
        # forms such as +create_users+ and +add_email_to_users+.
        #
        # @param table_name [String, nil] snake_case table name (e.g. +"users"+)
        # @param migrations [Hash, nil] +context[:migrations]+ hash; must have a +:recent+ key
        # @return [Boolean]
        def recently_migrated?(table_name, migrations)
          return false unless table_name && migrations.is_a?(Hash)

          cutoff = Time.zone.today - 30
          Array(migrations[:recent]).any? do |m|
            version = m[:version].to_s
            next false unless version.length >= 8

            migration_date = Date.strptime(version[0..7], '%Y%m%d')
            migration_date >= cutoff && migration_filename_matches_table?(m[:filename], table_name)
          rescue ArgumentError
            false
          end
        end

        private

        def displayable_column?(column)
          return false unless column.is_a?(Hash)

          column_name = column[:name]
          return false unless column_name.present? && column[:type].present?

          HOUSEKEEPING_COLUMNS.exclude?(column_name) && !column_name.to_s.end_with?('_id')
        end

        def migration_filename_matches_table?(filename, table_name)
          stem = File.basename(filename.to_s, '.rb').sub(/\A\d+_/, '')
          escaped_table_name = Regexp.escape(table_name.to_s)

          [
            /\Acreate_#{escaped_table_name}\z/,
            /\Achange_#{escaped_table_name}\z/,
            /\Aupdate_#{escaped_table_name}\z/,
            /\Aadd_.+_to_#{escaped_table_name}\z/,
            /\Aremove_.+_from_#{escaped_table_name}\z/,
            /\Arename_.+_(?:to|from)_#{escaped_table_name}\z/
          ].any? { |pattern| stem.match?(pattern) }
        end
      end
      private_constant :ColumnSummary
    end
  end
end
