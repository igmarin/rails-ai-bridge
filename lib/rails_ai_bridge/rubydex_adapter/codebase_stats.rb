# frozen_string_literal: true

module RailsAiBridge
  class RubydexAdapter
    # Computes high-level codebase statistics from a rubydex graph.
    #
    # Errors from the graph propagate; the adapter owns the logged rescue.
    class CodebaseStats
      # @param graph [Rubydex::Graph] an indexed rubydex graph
      # @param serializer [Serializer] for declaration_type classification
      # @param method_counter [MethodCounter] counts method definitions
      def initialize(graph, serializer:, method_counter:)
        @graph = graph
        @serializer = serializer
        @method_counter = method_counter
      end

      # @return [Hash] statistics about the indexed codebase
      def to_h
        declarations = @graph.declarations.to_a
        documents = @graph.documents.to_a
        types = declarations.map { |decl| @serializer.declaration_type(decl) }

        {
          total_files: documents.size,
          total_declarations: declarations.size,
          total_classes: types.count('class'),
          total_modules: types.count('module'),
          total_methods: @method_counter.count(declarations),
          total_constant_references: safe_count(:constant_references),
          total_method_references: safe_count(:method_references)
        }
      end

      private

      # Counts a graph collection, returning 0 when the graph lacks it or
      # enumerating it fails.
      # :reek:ManualDispatch -- graph API varies across rubydex versions
      def safe_count(method)
        return 0 unless @graph.respond_to?(method)

        @graph.public_send(method).count
      rescue StandardError
        0
      end
    end
    private_constant :CodebaseStats
  end
end
