# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Extracts ActiveRecord model metadata: associations, validations,
    # scopes, enums, callbacks, and class-level configuration.
    class ModelIntrospector
      include ModelSemanticEnrichment

      attr_reader :app, :config

      # Callback name prefixes omitted from generated model context to reduce framework noise.
      EXCLUDED_CALLBACKS = %w[autosave_associated_records_for].freeze

      # Initializes the ModelIntrospector with the host Rails application and loads the library configuration.
      #
      # Also prepares a path resolver so source-based metadata honors custom Rails path configuration.
      #
      # @param [Object] app - The Rails application instance to introspect.
      def initialize(app)
        @app    = app
        @config = RailsAiBridge.configuration
        @path_resolver = PathResolver.new(app)
      end

      # Builds a metadata map for all discovered ActiveRecord models.
      #
      # For each model, the map contains the extracted metadata hash; if extraction fails for a model,
      # its value will be a hash with an `:error` key and the error message.
      #
      # @return [Hash<String, Hash>] Mapping from model name to its metadata hash or
      #   `{ error: String }` on failure.
      def call
        warnings = eager_load_models!
        result = extract_all_models
        result[:warnings] = warnings if warnings.any?
        result
      end

      private

      # @return [Hash<String, Hash>] model name => metadata or +{ error: }+
      def extract_all_models
        classifier = ModelSemanticClassifier.new(
          core_model_names: config.core_models,
          through_model_names: ModelSemanticClassifier.through_join_model_names
        )
        discover_models.to_h { |model| [model.name, safe_model_details(model, classifier)] }
      end

      # @return [Hash] model metadata, or +{ error: }+ when extraction raises
      def safe_model_details(model, classifier)
        extract_model_details(model, classifier)
      rescue StandardError, ScriptError => error
        { error: error.message }
      end

      # Eager-loads the app so +ActiveRecord::Base.descendants+ is complete.
      # A broken file anywhere in the autoload paths (even a +LoadError+ or
      # +SyntaxError+, which are +ScriptError+s) must not crash introspection:
      # on failure we fall back to loading only the model directories and
      # report the failure so the caller knows the model list may be partial.
      #
      # @return [Array<String>] warnings (empty when eager loading succeeded)
      def eager_load_models!
        @app.eager_load! unless @app.config.eager_load
        []
      rescue StandardError, ScriptError => error
        eager_load_model_dirs
        [eager_load_warning(error)]
      end

      # @param error [Exception]
      # @return [String] one-line warning, also logged
      # :reek:UtilityFunction -- formats and logs; no instance state needed
      def eager_load_warning(error)
        # The message can quote source (SyntaxError) or paths; redact before it is logged or serialized.
        detail = Registry::MessageSanitizer.sanitize(error.message.lines.first&.chomp)
        warning = "eager load failed: #{error.class}: #{detail}"
        Rails.logger&.warn("[rails-ai-bridge] models: #{warning}")
        warning
      end

      # Best-effort Zeitwerk eager load of each configured +app/models+ directory.
      #
      # @return [void]
      def eager_load_model_dirs
        loader = Rails.autoloaders.main
        @path_resolver.directories_for('app/models').each do |dir|
          loader.eager_load_dir(dir.to_s)
        rescue StandardError, ScriptError
          next
        end
      end

      ##
      # Determines whether the model's database table is excluded by the inspector configuration.
      # @param [Class] model - The ActiveRecord model class whose table name will be checked.
      # @return [Boolean] `true` if the model's table name is listed as excluded in the configuration,
      #   `false` otherwise (returns `false` if the model has no table name or if an error occurs
      #   while retrieving it).
      def model_table_excluded?(model)
        # model.table_name can raise on STI subclasses that inherit a non-existent table
        tn = model.table_name
        return false if tn.nil? || tn.to_s.empty?

        config.excluded_table?(tn)
      rescue StandardError
        false
      end

      # Drops associations that name an excluded model or table (including +through+).
      #
      # @param associations [Array<Hash>] association descriptors from {AssociationExtractor}
      # @return [Array<Hash>]
      def filter_excluded_associations(associations)
        associations.reject { |assoc| excluded_association?(assoc) }
      end

      # @param assoc [Hash] association descriptor
      # @return [Boolean]
      def excluded_association?(assoc)
        [assoc[:class_name], assoc[:name], assoc[:through]].compact.any? do |value|
          ExclusionHelper.excluded_class_or_table?(value, config)
        end
      end

      # Drops generated association accessors that name an excluded table or model.
      #
      # @param names [Array<String>]
      # @return [Array<String>]
      def filter_excluded_method_names(names)
        names.reject { |name| excluded_method_name?(name) }
      end

      # @param name [String]
      # @return [Boolean]
      def excluded_method_name?(name)
        token = name.to_s.delete_suffix('=')
        stems = [token, token.delete_suffix('_ids'), token.delete_suffix('_id')].uniq
        stems.any? { |stem| stem.present? && ExclusionHelper.excluded_class_or_table?(stem, config) }
      end

      # Discovers application ActiveRecord model classes subject to configuration and table exclusions.
      #
      # Returns an array of model classes sorted by name. The list excludes:
      # - models if `ActiveRecord::Base` is not defined (returns an empty array),
      # - abstract models,
      # - models without a name,
      # - models whose name appears in `config.excluded_models`,
      # - models whose table is excluded via `model_table_excluded?`.
      #
      # Returns an empty array if `ActiveRecord::Base` is not defined.
      #
      # @return [Array<Class>] Array of discovered model classes sorted by name.
      def discover_models
        return [] unless defined?(ActiveRecord::Base)

        ActiveRecord::Base.descendants.reject do |model|
          model.abstract_class? ||
            model.name.nil? ||
            config.excluded_models.include?(model.name) ||
            model_table_excluded?(model)
        end.sort_by(&:name)
      end

      # Build a metadata hash describing the given ActiveRecord model.
      #
      # Populates model structural metadata, semantic classification results, and source-derived
      # macro signals.
      #
      # @param [Class] model - The ActiveRecord model class to introspect.
      # @param [Object] classifier - A semantic classifier responding to `call(model)` that returns
      #   a hash with `:tier` and `:reason`.
      # @return [Hash] A compacted hash of metadata including:
      #   - `:table_name` - model's table name
      #   - `:associations` - array of association descriptors
      #   - `:validations` - array of validation descriptors
      #   - `:scopes` - array of scope names
      #   - `:enums` - hash of enum attributes to keys
      #   - `:callbacks` - hash of callbacks by type
      #   - `:concerns` - array of included concern module names
      #   - `:class_methods` - array of public class method names (capped)
      #   - `:instance_methods` - array of public instance method names (capped)
      #   - `:semantic_tier` - classifier-assigned tier
      #   - `:semantic_tier_reason` - classifier-provided reason
      #   - additional keys extracted from the model source (e.g., `:has_secure_password`, `:encrypts`, attachment macros, `:delegations`, etc.)
      #   Nil-valued entries are removed from the returned hash.
      def extract_model_details(model, classifier)
        method_extractor = MethodExtractor.new(model)
        details = {
          name: model.name,
          table_name: model.table_name,
          associations: filter_excluded_associations(AssociationExtractor.new(model).call),
          validations: extract_validations(model),
          scopes: extract_scopes(model),
          enums: extract_enums(model),
          callbacks: CallbackExtractor.new(model, excluded_prefixes: EXCLUDED_CALLBACKS).call,
          concerns: extract_concerns(model),
          class_methods: filter_excluded_method_names(method_extractor.extract_class_methods),
          instance_methods: filter_excluded_method_names(method_extractor.extract_instance_methods)
        }

        tier = classifier.call(model)
        details[:semantic_tier] = tier[:tier]
        details[:semantic_tier_reason] = tier[:reason]

        # Source-based macro extractions
        macros = extract_source_macros(model)
        details.merge!(macros)

        # Rubydex semantic analysis (when available)
        semantic = extract_semantic_data(model)
        details.merge!(semantic) if semantic.any?

        details.compact
      end

      def extract_validations(model)
        model.validators.map do |validator|
          {
            kind: validator.kind.to_s,
            attributes: validator.attributes.map(&:to_s),
            options: sanitize_options(validator.options)
          }
        end
      end

      def extract_scopes(model)
        source_path = model_source_path(model)
        return [] unless source_path && File.exist?(source_path)

        File.read(source_path).scan(/^\s*scope\s+:(\w+)/).flatten
      rescue StandardError
        []
      end

      # Resolves the source file for an ActiveRecord model using the configured
      # logical +app/models+ path before falling back to conventional locations.
      #
      # @param model [Class] ActiveRecord model class
      # @return [String, nil] absolute source path when present
      def model_source_path(model)
        underscored = model.name.underscore
        @path_resolver.existing_file_for('app/models', "#{underscored}.rb")
      end

      def extract_enums(model)
        return {} unless model.respond_to?(:defined_enums)

        model.defined_enums.transform_values(&:keys)
      end

      def extract_concerns(model)
        model.ancestors
             .select { |mod| mod.is_a?(Module) && !mod.is_a?(Class) }
             .reject { |mod| mod.name&.start_with?('ActiveRecord', 'ActiveModel', 'ActiveSupport') }
             .filter_map(&:name)
      end

      def extract_source_macros(model)
        path = model_source_path(model)
        return {} unless path && File.exist?(path)

        SourceMacroExtractor.new(File.read(path)).call
      rescue StandardError
        {}
      end

      def sanitize_options(options)
        options.reject { |_key, val| val.is_a?(Proc) || val.is_a?(Regexp) }
               .transform_values(&:to_s)
      end
    end
  end
end
