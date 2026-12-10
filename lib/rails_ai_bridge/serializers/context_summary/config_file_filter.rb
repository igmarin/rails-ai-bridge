# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module ContextSummary
      # Drops secret-bearing config paths before they reach generated context.
      module ConfigFileFilter
        extend self

        # Config paths that should not be copied into generated context because their
        # names directly reveal secret-bearing files or credential material.
        SENSITIVE_CONFIG_BASENAMES = %w[
          .env .envrc application.yml credentials.yml credentials.yml.enc master.key
          secrets.yml secrets.yml.enc settings.yml
        ].freeze
        private_constant :SENSITIVE_CONFIG_BASENAMES

        # File extensions commonly used for private keys and encrypted key stores.
        SENSITIVE_CONFIG_EXTENSIONS = %w[.key .pem .p12 .pfx].freeze
        private_constant :SENSITIVE_CONFIG_EXTENSIONS

        # Path segments that frequently hold secret material in custom app contexts.
        SENSITIVE_CONFIG_SEGMENTS = %w[credentials private secrets].freeze
        private_constant :SENSITIVE_CONFIG_SEGMENTS

        # Filters config file paths down to entries safe for generated assistant context.
        #
        # @param files [Array<String>, nil] config file paths from convention detection
        # @param limit [Integer, nil] optional maximum safe paths to return
        # @return [Array<String>] safe config file paths, preserving input order
        def safe_config_files(files, limit: nil)
          safe_files = Array(files).reject { |path| sensitive_config_file?(path) }
          limit ? safe_files.first(limit) : safe_files
        end

        # Returns true for config paths that are secret-bearing by name, even when
        # only the path is exposed and file contents are never read.
        #
        # @param path [String, nil] relative config path
        # @return [Boolean] whether the path should be omitted from generated context
        def sensitive_config_file?(path)
          normalized = normalized_config_path(path)
          basename = File.basename(normalized)

          dotenv_file?(basename) ||
            sensitive_config_basename?(basename) ||
            SENSITIVE_CONFIG_EXTENSIONS.include?(File.extname(basename)) ||
            sensitive_config_path_segment?(normalized) ||
            rails_environment_credentials?(normalized)
        end

        private

        def normalized_config_path(path)
          path.to_s.tr('\\', '/').downcase
        end

        def dotenv_file?(basename)
          basename == '.env' || basename.start_with?('.env.')
        end

        def sensitive_config_basename?(basename)
          SENSITIVE_CONFIG_BASENAMES.include?(basename)
        end

        def sensitive_config_path_segment?(path)
          path.split('/').intersect?(SENSITIVE_CONFIG_SEGMENTS)
        end

        def rails_environment_credentials?(path)
          path.match?(%r{\Aconfig/credentials/.+\.yml\.enc\z})
        end
      end
      private_constant :ConfigFileFilter
    end
  end
end
