# frozen_string_literal: true

require 'cgi'

module RailsAiBridge
  module Resources
    # MCP resource templates (models, views, Stimulus controllers, context
    # providers) and the templated read path.
    # Extended into {Resources}, so its methods run with +self == Resources+.
    module Templates
      # URI pattern for matching model resource URIs (rails://models/{name})
      MODEL_URI_PATTERN = %r{\Arails://models/(.+)\z}

      # URI pattern for matching view resource URIs (rails://views/{path})
      VIEW_URI_PATTERN = %r{\Arails://views/(.+)\z}

      # URI pattern for matching stimulus controller URIs (rails://stimulus/{name})
      STIMULUS_URI_PATTERN = %r{\Arails://stimulus/(.+)\z}

      # URI pattern for matching context provider URIs (rails://context-providers/{name})
      CONTEXT_PROVIDER_URI_PATTERN = %r{\Arails://context-providers/(.+)\z}

      # Error message template for missing models
      MODEL_NOT_FOUND_ERROR = "Model '%s' not found"

      # Error message template for missing views
      VIEW_NOT_FOUND_ERROR = "View '%s' not found"

      # Error message template for missing stimulus controllers
      STIMULUS_NOT_FOUND_ERROR = "Stimulus controller '%s' not found"

      # Builds the list of +MCP::ResourceTemplate+ objects for URI-template resources.
      # Intended to be passed to +MCP::Server.new(resource_templates: ...)+ at construction time.
      #
      # @return [Array<MCP::ResourceTemplate>]
      def build_templates
        [
          MCP::ResourceTemplate.new(
            uri_template: 'rails://models/{name}',
            name: 'Model Details',
            description: 'Detailed information about a specific ActiveRecord model',
            mime_type: JSON_MIME_TYPE
          ),
          MCP::ResourceTemplate.new(
            uri_template: 'rails://views/{path}',
            name: 'View Details',
            description: 'Detailed information about a specific view template or partial',
            mime_type: JSON_MIME_TYPE
          ),
          MCP::ResourceTemplate.new(
            uri_template: 'rails://stimulus/{name}',
            name: 'Stimulus Controller Details',
            description: 'Detailed information about a specific Stimulus controller',
            mime_type: JSON_MIME_TYPE
          ),
          MCP::ResourceTemplate.new(
            uri_template: 'rails://context-providers/{name}',
            name: 'Context Provider Details',
            description: 'Detailed information about a specific context provider declared in the registry manifest',
            mime_type: JSON_MIME_TYPE
          )
        ]
      end

      private

      # Resolves templated resource URIs (models, views, stimulus, context providers).
      # Tries each template pattern in order until one matches.
      # @param uri [String] templated resource URI
      # @return [Hash, nil] resource data or nil if no pattern matches
      def read_templated_resource(uri)
        read_model_resource(uri) ||
          read_view_template_resource(uri) ||
          read_stimulus_template_resource(uri) ||
          read_context_provider_resource(uri)
      end

      # Resolves model-specific resource URIs.
      # Extracts model name from URI and fetches from context.
      # @param uri [String] model resource URI (rails://models/{name})
      # @return [Hash, nil] model data or error hash
      def read_model_resource(uri)
        match = uri.match(MODEL_URI_PATTERN)
        return nil unless match

        model_name = CGI.unescape(match[1])
        models = fetch_context_section(:models)
        models[model_name] || { error: MODEL_NOT_FOUND_ERROR % model_name }
      end

      # Resolves view-specific resource URIs.
      # Extracts path from URI and analyzes view file.
      # @param uri [String] view resource URI (rails://views/{path})
      # @return [Hash, nil] view analysis or error hash
      def read_view_template_resource(uri)
        match = uri.match(VIEW_URI_PATTERN)
        return nil unless match

        path = CGI.unescape(match[1])
        read_view_resource(path)
      end

      # Resolves Stimulus controller-specific resource URIs.
      # Extracts controller name from URI and fetches from context.
      # @param uri [String] stimulus resource URI (rails://stimulus/{name})
      # @return [Hash, nil] controller data or error hash
      def read_stimulus_template_resource(uri)
        match = uri.match(STIMULUS_URI_PATTERN)
        return nil unless match

        name = CGI.unescape(match[1])
        read_stimulus_resource(name)
      end

      # Resolves context provider-specific resource URIs.
      # Extracts provider name from URI and looks it up in the registry manifest.
      # @param uri [String] context provider resource URI (rails://context-providers/{name})
      # @return [Hash, nil] provider data or nil if no pattern matches
      def read_context_provider_resource(uri)
        match = uri.match(CONTEXT_PROVIDER_URI_PATTERN)
        return nil unless match

        name = CGI.unescape(match[1])
        read_context_provider(name)
      end

      # Analyzes a view file and returns structured information.
      # Handles security errors and missing files gracefully.
      # @param path [String] relative path to view file
      # @return [Hash] view analysis or error hash
      # :reek:TooManyStatements -- nil guard adds one statement over threshold
      def read_view_resource(path)
        app = AppScope.current_app
        return { error: 'No Rails application available' } unless app

        ViewFileAnalyzer.call(root: app.root, app: app, relative_path: path)
      rescue SecurityError => error
        { error: error.message }
      rescue Errno::ENOENT
        { error: VIEW_NOT_FOUND_ERROR % path }
      end

      # Fetches Stimulus controller data by name.
      # Uses case-insensitive matching for controller names.
      # @param name [String] controller name to find
      # @return [Hash] controller data or error hash
      def read_stimulus_resource(name)
        data = fetch_context_section(:stimulus)
        controllers = Array(data[:controllers])
        find_controller_by_name(controllers, name) || { error: STIMULUS_NOT_FOUND_ERROR % name }
      end

      # Finds a controller by case-insensitive name match.
      # Encapsulates the case-insensitive comparison logic.
      # @param controllers [Array<Hash>] list of controller entries
      # @param name [String] controller name to find
      # @return [Hash, nil] matching controller or nil
      def find_controller_by_name(controllers, name)
        controllers.find do |entry|
          entry[:name].to_s.casecmp?(name)
        end
      end
    end
  end
end
