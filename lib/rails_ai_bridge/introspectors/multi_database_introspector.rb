# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Discovers multi-database configuration: multiple databases, replicas,
    # sharding, and database-specific model assignments.
    class MultiDatabaseIntrospector
      attr_reader :app

      def initialize(app)
        @app = app
        @path_resolver = PathResolver.new(app)
      end

      # @return [Hash] multi-database configuration
      def call
        dbs = discover_databases
        {
          databases: dbs,
          replicas: discover_replicas,
          sharding: detect_sharding,
          model_connections: detect_model_connections,
          multi_db: dbs.size > 1
        }
      rescue StandardError => error
        { error: error.message }
      end

      private

      def root
        app.root.to_s
      end

      def discover_databases
        if defined?(ActiveRecord::Base)
          configs = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env)
          configs.map do |config|
            info = { name: config.name, adapter: config.adapter }
            info[:database] = anonymize_db_name(config.database) if config.database
            info[:replica] = true if config.respond_to?(:replica?) && config.replica?
            info
          end
        else
          parse_database_yml
        end
      rescue StandardError => error
        log_warning('multi_database.configurations_failed', error)
        parse_database_yml
      end

      # :reek:FeatureEnvy -- reads replica flags off each database config
      def discover_replicas
        if defined?(ActiveRecord::Base)
          configs = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env)
          configs.select { |c| c.respond_to?(:replica?) && c.replica? }.map do |config|
            { name: config.name, adapter: config.adapter }
          end
        else
          []
        end
      rescue StandardError => error
        log_warning('multi_database.replicas_failed', error)
        []
      end

      # :reek:TooManyStatements -- exist guard, read, match and logged rescue
      def detect_sharding
        database_yml = File.join(root, 'config/database.yml')
        return nil unless File.exist?(database_yml)

        content = File.read(database_yml)
        { detected: true, note: 'Sharding configuration found in database.yml' } if content.match?(/shard/i)
      rescue StandardError => error
        log_warning('multi_database.sharding_failed', error)
        nil
      end

      def detect_model_connections
        connections = []
        @path_resolver.glob_for('app/models', '**/*.rb').each do |path|
          content = File.read(path)
          model_name = File.basename(path, '.rb').camelize

          if (match = content.match(/connects_to\s+(.*?\n(?:\s+.*\n)*)/m))
            connects_to_text = match[1].strip.gsub(/\s+/, ' ')
            connections << {
              model: model_name,
              connects_to: connects_to_text
            }
          end

          if content.match?(/connected_to\b/) && connections.none? do |c|
            c[:model] == model_name
          end
            connections << { model: model_name, uses_connected_to: true }
          end
        rescue StandardError => error
          log_warning('multi_database.model_read_failed', error)
          next
        end

        connections.sort_by { |c| c[:model] }
      end

      def parse_database_yml
        path = File.join(root, 'config/database.yml')
        return [] unless File.exist?(path)

        content = File.read(path)
        databases = []
        current_env = defined?(Rails) ? Rails.env : 'development'
        in_env = false
        skip_keys = %w[adapter database host port username password encoding pool timeout socket url]

        content.each_line do |line|
          if line.match?(/\A#{current_env}:/)
            in_env = true
            next
          elsif line.match?(/\A\w+:/) && in_env
            break
          end

          next unless in_env

          if line.match?(/\A\s{2}(\w+):/) && line.exclude?('<<')
            db_name = line.strip.chomp(':')
            databases << { name: db_name } unless skip_keys.include?(db_name)
          end
        end

        databases
      rescue StandardError => error
        log_warning('multi_database.database_yml_failed', error)
        []
      end

      def anonymize_db_name(name)
        return name unless name

        if name.start_with?('postgres://', 'mysql://', 'sqlite://')
          URI.parse(name).path.sub('/', '')
        else
          name
        end
      rescue StandardError
        # Unparseable URL: 'external' is the placeholder; logging would echo the URL and its credentials.
        'external'
      end

      # Sanitized one-line warning, same shape as +RubydexAdapter::MethodCounter.log_warning+.
      #
      # @param event [String] event name
      # @param error [StandardError] the rescued error
      # @return [void]
      # :reek:UtilityFunction -- formats the rescued error; no instance state needed
      def log_warning(event, error)
        message = Registry::MessageSanitizer.sanitize(error.message)
        SafeLogger.warn("[rails-ai-bridge] #{event}: #{error.class}: #{message}")
      end
    end
  end
end
