# frozen_string_literal: true

module RailsAiBridge
  class RubydexAdapter
    # Builds the rubydex graph index from Ruby source files.
    #
    # Scans a project root for +.rb+ files, excluding common
    # non-source directories, creates a graph, indexes all
    # matching files, and resolves references.
    #
    # == Deliberately uncapped
    #
    # +source_files+ skips the +max_files_per_path+ cap on purpose. Its list
    # never reaches generated context: it only feeds +Rubydex::Graph+. The
    # context-facing readers bound their own slices - +RubydexAdapter#search+
    # (+max_results+), +RelatedModels+ (LIMIT), +SemanticIntrospector+
    # (+first(MAX_HOTSPOTS)+, +first(MAX_PATTERN_DECLARATIONS)+, inheritance
    # tree +first(15)+) - while the adapter's bulk surfaces (+all_declarations+,
    # +descendants+, +ancestors+, +constant_references+) are uncapped and only
    # ever consumed through those bounded slices. Capping the index would
    # silently drop declarations in apps with more than the cap's worth of
    # +.rb+ files and make semantic enrichment answer wrongly without
    # warning - the silent-truncation failure mode this project avoids
    # elsewhere. Index cost is controlled by incremental reindexing and the
    # +rubydex_*+ config instead.
    class Indexer
      EXCLUDED_DIRS = %w[node_modules tmp log vendor .git .bundle].freeze

      # Builds and returns a resolved rubydex graph for the given root.
      #
      # @param root [String] the project root directory path
      # @return [Rubydex::Graph] indexed and resolved graph
      # @raise [StandardError] when indexing or resolving fails
      def build(root)
        self.class.build_index(root)
      end

      def self.build_index(root)
        graph = ::Rubydex::Graph.new
        index_files(graph, root)
        graph.resolve
        graph
      end

      def self.index_files(graph, root)
        graph.index_all(source_files(root))
      end

      # Collects all non-excluded Ruby source files under the project root.
      #
      # Uncapped by design - see "Deliberately uncapped" above.
      #
      # @param root [String] the project root directory path
      # @return [Array<String>] absolute file paths
      def self.source_files(root)
        root = File.expand_path(root)
        Dir.glob(File.join(root, '**', '*.rb')).reject do |path|
          components = path.sub("#{root}/", '').split('/')
          EXCLUDED_DIRS.intersect?(components)
        end
      end
    end
  end
end
