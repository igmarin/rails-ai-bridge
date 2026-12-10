# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module ContextSummary
      # Model complexity, task relevance and semantic-tier grouping for compact outputs.
      module ModelRanking
        extend self # rubocop:disable Style/ModuleFunction -- public methods must stay public when ContextSummary extends this module

        # Complexity score for a single model's introspection data.
        # Used by compact serializers to surface the most architecturally significant
        # models (high association/validation/callback/scope counts) first.
        #
        # @param data [Hash] single-model entry from +context[:models]+
        # @return [Integer] non-negative score; higher = more complex
        def model_complexity_score(data)
          Array(data[:associations]).size +
            Array(data[:validations]).size +
            Array(data[:callbacks]).size +
            Array(data[:scopes]).size
        end

        # Task-relevance score for passive context ordering.
        #
        # @param data [Hash] single-model entry from +context[:models]+
        # @param name [String, nil] model class name
        # @param context [Hash] full introspection hash
        # @return [Integer] non-negative score; higher = more relevant
        def model_relevance_score(data, name: nil, context: {})
          ModelRelevance.new(data: data, name: name, context: context).score
        end

        # Valid model entries sorted by task relevance, then model name for stable
        # deterministic output when scores tie.
        #
        # @param models [Hash] model payloads keyed by model name
        # @param context [Hash] full introspection hash
        # @return [Array<Array(String, Hash)>]
        def models_by_relevance(models, context: {})
          return [] unless models.is_a?(Hash)

          models.select { |_name, data| data.is_a?(Hash) && !data[:error] }
                .sort_by { |name, data| [-model_relevance_score(data, name: name, context: context), name.to_s] }
        end

        # Valid model names grouped by semantic tier while preserving relevance ordering.
        #
        # @param models [Hash] model payloads keyed by model name
        # @param context [Hash] full introspection hash
        # @return [Hash{String => Array<String>}]
        def models_grouped_by_semantic_tier(models, context: {})
          models_by_relevance(models, context: context).each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(name, data), groups|
            groups[semantic_tier_for(data)] << name
          end
        end

        # @param data [Hash, Object] single-model entry
        # @return [String] semantic tier with a stable fallback
        def semantic_tier_for(data)
          (data.is_a?(Hash) && data[:semantic_tier].presence) || 'supporting'
        end

        # Calculates model ordering relevance for compact context summaries.
        class ModelRelevance
          # Semantic-tier weights used before structural complexity and activity signals.
          TIER_SCORES = {
            'core_entity' => 100,
            'rich_join' => 35,
            'supporting' => 20,
            'pure_join' => 5
          }.freeze

          def initialize(data:, name:, context:)
            @data = data
            @name = name
            @context = context
          end

          # @return [Integer] model task-relevance score
          def score
            return 0 unless @data.is_a?(Hash)

            tier_score +
              ModelRanking.model_complexity_score(@data) +
              route_density +
              recent_migration_score +
              database_size_score
          end

          private

          def tier_score
            TIER_SCORES.fetch(@data[:semantic_tier].to_s, 20)
          end

          def route_density
            by_controller = @context.dig(:routes, :by_controller)
            return 0 unless by_controller.is_a?(Hash)

            route_keys.sum { |key| Array(by_controller[key]).size }
          end

          def route_keys
            [controller_route_key, table_name].compact_blank.uniq
          end

          def controller_route_key
            @name.to_s.delete_suffix('Controller').underscore.pluralize if @name
          end

          def table_name
            @data[:table_name].to_s
          end

          def recent_migration_score
            ColumnSummary.recently_migrated?(table_name, @context[:migrations]) ? 5 : 0
          end

          def database_size_score
            case DatabaseSize.bucket_for_table(@context, table_name)
            when 'hot' then 12
            when 'large' then 8
            when 'medium' then 3
            else 0
            end
          end
        end
        private_constant :ModelRelevance
      end
      private_constant :ModelRanking
    end
  end
end
