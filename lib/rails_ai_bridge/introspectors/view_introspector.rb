# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Scans view layer: layouts, templates, partials, helpers,
    # view components, and template engine detection.
    #
    # Module boundaries (collaborators live in +view_introspector/+ and reopen this class):
    # - {TemplateIndex} groups renderable templates by controller directory.
    # - {PartialIndex} splits partials into shared and per-controller lists.
    # - {HelperExtractor} regex-scans +app/helpers+ for method names.
    # - {TemplateEngineDetector} infers engines from view file extensions.
    #
    # This class keeps path globbing for layouts, templates, partials and view components,
    # assembles the result hash, wraps any error as +{ error: msg }+, and owns {PROVENANCE}.
    class ViewIntrospector
      # Evidence origin of each listing. Files found on disk are observed live, helper methods are
      # scanned with a regex, and template engines are inferred from file extensions.
      PROVENANCE = {
        layouts: :live,
        templates: :live,
        partials: :live,
        helpers: :regex,
        view_components: :live,
        template_engines: :heuristic
      }.freeze

      attr_reader :app

      # Initializes the view introspector and path resolver.
      #
      # @param app [Rails::Application] host Rails application
      def initialize(app)
        @app = app
        @path_resolver = PathResolver.new(app)
      end

      # Builds a read-only summary of layouts, templates, partials, helpers,
      # components, and template engines discovered through configured Rails
      # paths.
      #
      # @return [Hash] view-layer metadata with a +:provenance+ map per listing, or an +:error+ key when detection fails
      def call
        {
          layouts: extract_layouts,
          templates: extract_templates,
          partials: extract_partials,
          helpers: extract_helpers,
          view_components: extract_view_components,
          template_engines: detect_template_engines,
          provenance: PROVENANCE
        }
      rescue StandardError => error
        { error: error.message }
      end

      private

      def extract_layouts
        @path_resolver.glob_for('app/views', 'layouts/*').filter_map do |path|
          File.basename(path) if File.file?(path)
        end.sort
      end

      def extract_templates
        templates = TemplateIndex.new
        @path_resolver.glob_for('app/views', '**/*').each do |path|
          next if File.directory?(path)

          templates.add(view_relative_path(path))
        end

        templates.to_h
      end

      def extract_partials
        partials = PartialIndex.new

        @path_resolver.glob_for('app/views', '**/_*').each do |path|
          partials.add(view_relative_path(path))
        end

        partials.to_h
      end

      def extract_helpers
        HelperExtractor.new(@path_resolver).call
      end

      def extract_view_components
        @path_resolver.files_for('app/components', extension: 'rb').filter_map do |path|
          logical_relative_path(path, logical_path: 'app/components').delete_suffix('.rb')
        end.sort
      end

      def detect_template_engines
        TemplateEngineDetector.new(@path_resolver).call
      end

      def view_relative_path(path)
        logical_relative_path(path, logical_path: 'app/views')
      end

      # Converts an absolute path to a path relative to the requested logical Rails path.
      #
      # @param path [String] absolute file path
      # @param logical_path [String] logical Rails path key
      # @return [String] relative path beneath the logical path
      def logical_relative_path(path, logical_path:)
        @path_resolver.logical_file_path(path, logical_path: logical_path).delete_prefix("#{logical_path}/")
      end
    end
  end
end
