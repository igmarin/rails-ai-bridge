# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module Providers
      module Collaborators
        # Builds the shared Key models rows and overflow line for provider serializers.
        class KeyModelLinesBuilder
          NAME_FORMATTERS = {
            plain: ->(name, _data) { "- #{name}" },
            bold: ->(name, _data) { "- **#{name}**" },
            cursor: ->(name, data) { cursor_name_line(name, data) }
          }.freeze
          private_constant :NAME_FORMATTERS

          # @param models [Array<Array(String, Hash)>] model +[name, data]+ pairs, already sorted
          # @param context [Hash] introspection context with schema and migration data
          # @param options [Hash] row and overflow settings
          # @option options [Integer] :limit maximum model rows (required)
          # @option options [Symbol] :name_style +:plain+, +:bold+ or +:cursor+; any other value renders as +:plain+
          # @option options [Integer] :assoc_count maximum associations listed per row (required)
          # @option options [String, nil] :remainder_line format string with +%<count>s+; omitted means no overflow line
          # @option options [Integer] :total_count total the overflow count is based on; defaults to +models.size+
          # @return [Array<String>] formatted model rows and the optional remainder line
          def self.call(models, context, **options)
            append_remainder(model_lines(models, options.merge(context: context)), models.size, options)
          end

          def self.append_remainder(lines, model_count, options)
            remainder_line = options[:remainder_line]
            remainder = options.fetch(:total_count, model_count) - options[:limit]
            lines << format(remainder_line, count: remainder) if remainder_line && remainder.positive?
            lines
          end
          private_class_method :append_remainder

          def self.model_lines(models, options)
            models.first(options[:limit]).map { |name, data| model_line(name, data, options) }
          end
          private_class_method :model_lines

          def self.model_line(name, data, options)
            context = options[:context]
            associations = association_lines(data, options[:assoc_count])
            line = NAME_FORMATTERS.fetch(options[:name_style], NAME_FORMATTERS[:plain]).call(name, data)
            line += " — #{associations}" unless associations.empty?
            line + ModelLineFormatter.columns_section(data, context.dig(:schema, :tables) || {}) +
              ModelLineFormatter.migration_section(data, context[:migrations])
          end
          private_class_method :model_line

          def self.association_lines(data, count)
            associations = (data[:associations] || []).first(count)
            associations.map { |association| "#{association[:type]} :#{association[:name]}" }.join(', ')
          end
          private_class_method :association_lines

          def self.cursor_name_line(name, data)
            "- #{name} (#{(data[:associations] || []).size} associations, table: #{data[:table_name] || '?'})#{enum_suffix(data)}"
          end
          private_class_method :cursor_name_line

          def self.enum_suffix(data)
            names = (data[:enums] || {}).keys
            " [enums: #{names.join(', ')}]" if names.any?
          end
          private_class_method :enum_suffix
        end
      end
    end
  end
end
