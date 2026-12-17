# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Resolves configured Rails logical paths to filesystem paths without leaking
    # machine-specific absolute paths into generated assistant context.
    #
    # == Architectural role: intentional shared utility
    #
    # PathResolver is deliberately used by every introspector that needs to
    # locate files on disk (controller, model, view, stimulus, turbo, auth,
    # api, config, action_text, activeStorage, nonArModels — 11 introspectors)
    # plus ViewFileAnalyzer — 12 callers in total. It is NOT a god class
    # despite high betweenness centrality in graph analyses: a foundational
    # path-resolution utility is expected to sit at the centre of the
    # introspector graph. Splitting it would spread path-safety logic
    # (traversal guards, safe joins) across multiple files and weaken the
    # single responsibility it currently holds.
    #
    # == Fixed-location readers use Dir.glob on purpose
    #
    # Introspectors that read fixed locations (locales, migrations, rake tasks,
    # seeds, middleware, mailboxes, initializers, test trees) call +Dir.glob+
    # directly rather than this resolver. +app.paths+ cannot relocate those
    # directories, so resolving them through it adds nothing. Readers that can
    # return large lists still apply +max_files_per_path+ themselves (see
    # TestIntrospector) and must log dropped matches through
    # {PathResolver.warn_truncated} so the cap-and-warn behavior stays identical
    # everywhere.
    #
    # The three private helper classes — SafeRelativePath, SafeJoin, and
    # ConfiguredPathsError — are kept nested and private_constant so they
    # cannot leak into the public API or be referenced by callers. This
    # keeps the safety surface area small and auditable in one file.
    #
    # If a future graph analysis flags this class again, check the
    # betweenness centrality against the caller count before proposing a
    # split: a utility with many callers and a single responsibility is
    # healthy, not smelly.
    class PathResolver
      # Logs, once through {SafeLogger}, that a capped file read kept only the
      # first +cap+ of +count+ matches. Shared by {#glob_for} and the fixed-location
      # readers that cap their own lists (TestIntrospector). Only the call-site
      # label and the relative glob are logged, never absolute paths, so the
      # app root stays out of logs.
      #
      # @param source [String] logical call-site name, e.g. 'PathResolver#glob_for'
      # @param glob [String] quoted logical label and relative pattern, e.g. +"app/views" "**/*"+
      # @param count [Integer] total matches before truncation
      # @param cap [Integer] max_files_per_path in effect
      # @return [nil]
      def self.warn_truncated(source, glob, count, cap)
        SafeLogger.warn(
          "[rails-ai-bridge] #{source} #{glob}: " \
          "#{count} matches, kept the first #{cap} (max_files_per_path)"
        )
      end
      # Conventional root-relative directory for each Rails logical path. Shared with
      # {RailsAiBridge::StaticApp::CONVENTIONAL_PATHS}; logical paths not listed resolve to themselves.
      CONVENTIONAL_PATHS = {
        'app/models' => 'app/models',
        'app/controllers' => 'app/controllers',
        'app/views' => 'app/views',
        'app/jobs' => 'app/jobs',
        'app/mailers' => 'app/mailers',
        'app/helpers' => 'app/helpers',
        'app/assets' => 'app/assets',
        'config' => 'config',
        'db' => 'db',
        'lib' => 'lib',
        'test' => 'test',
        'spec' => 'spec'
      }.freeze

      # Validates user-provided relative paths before filesystem operations.
      class SafeRelativePath
        # @param path [String] caller-provided relative path or glob pattern
        # @param argument_name [String] name used in validation errors
        def initialize(path, argument_name:)
          @path = path
          @argument_name = argument_name
        end

        # @return [String] normalized safe relative path
        # @raise [ArgumentError] when the path is absolute or contains traversal
        def to_s
          raise ArgumentError, "#{@argument_name} must be a safe relative path" if unsafe?

          normalized
        end

        private

        def unsafe?
          normalized.empty? || normalized.start_with?('/') || windows_absolute? || normalized.split('/').include?('..')
        end

        def windows_absolute?
          normalized.match?(%r{\A[A-Za-z]:/})
        end

        def normalized
          @normalized ||= @path.to_s.tr('\\', '/')
        end
      end
      private_constant :SafeRelativePath

      # Joins a base directory and a safe relative file while keeping the result
      # inside the base directory.
      class SafeJoin
        # @param directory [String] absolute base directory
        # @param relative_file [String] validated relative file path
        def initialize(directory, relative_file)
          @directory = directory
          @relative_file = relative_file
        end

        # @return [String] absolute candidate path
        # @raise [ArgumentError] when the joined path escapes the directory
        def to_s
          raise ArgumentError, 'relative_file must stay within the resolved directory' unless candidate.start_with?(directory_prefix)

          candidate
        end

        private

        def candidate
          @candidate ||= File.expand_path(File.join(expanded_directory, @relative_file))
        end

        def directory_prefix
          "#{expanded_directory}#{File::SEPARATOR}"
        end

        def expanded_directory
          @expanded_directory ||= File.expand_path(@directory)
        end
      end
      private_constant :SafeJoin

      # Handles unexpected Rails path registry failures visibly while preserving
      # the resolver's conventional fallback outside development.
      class ConfiguredPathsError
        # @param logical_path [String] Rails path key being resolved
        # @param error [StandardError] failure raised by the path registry
        def initialize(logical_path, error)
          @logical_path = logical_path
          @error = error
        end

        # @return [Array] empty fallback path list
        # @raise [StandardError] re-raises the original error in development
        def fallback
          raise @error if development?

          logger&.error("RailsAiBridge::Introspectors::PathResolver failed to read path #{@logical_path.inspect}: #{@error.class}: #{@error.message}")
          []
        end

        private

        def development?
          environment&.development?
        end

        def environment
          rails.env if defined?(Rails.env)
        end

        def logger
          rails.logger if defined?(Rails.logger)
        end

        def rails
          @rails ||= Object.const_get(:Rails)
        end
      end
      private_constant :ConfiguredPathsError

      # @param app [Rails::Application] host Rails application
      def initialize(app)
        @app = app
        @root = app.root.to_s
      end

      # Resolves directories for a logical Rails path.
      #
      # Configured +app.paths+ entries are preferred. When none are configured,
      # the conventional root-relative directory is returned.
      #
      # @param logical_path [String] Rails path key, such as +"app/models"+
      # @return [Array<String>] absolute directory paths
      def directories_for(logical_path)
        entries = configured_paths_for(logical_path)
        entries = [CONVENTIONAL_PATHS.fetch(logical_path, logical_path)] if entries.empty?

        entries.map { |path| File.expand_path(path.to_s, @root) }.uniq
      end

      # Finds files under every directory for a logical Rails path.
      #
      # Results are sorted then truncated to
      # {Config::Introspection#max_files_per_path} (default
      # {Config::Introspection::DEFAULT_MAX_FILES_PER_PATH}).
      #
      # @param logical_path [String] Rails path key, such as +"app/models"+
      # @param extension [String] file extension without a leading dot
      # @return [Array<String>] absolute file paths
      def files_for(logical_path, extension:)
        glob_for(logical_path, "**/*.#{extension}")
      end

      # Finds files matching a glob under every directory for a logical Rails path.
      #
      # The pattern must be a safe relative glob. Absolute paths and traversal
      # segments are rejected before +Dir.glob+ runs. Existing matches are kept
      # only when +File.realpath+ stays inside the resolved directory or app root.
      # Matches are then de-duplicated (configured roots may overlap), sorted and truncated to
      # {Config::Introspection#max_files_per_path} (default
      # {Config::Introspection::DEFAULT_MAX_FILES_PER_PATH}).
      # The cap applies per call, not per logical path: separate calls under the
      # same logical path can each return up to the cap. When matches are
      # dropped, one warning is logged through {RailsAiBridge::SafeLogger}.
      #
      # @param logical_path [String] Rails path key, such as +"app/views"+
      # @param pattern [String] glob pattern relative to each resolved directory
      # @return [Array<String>] absolute file paths
      # @raise [ArgumentError] when +pattern+ is absolute or contains traversal segments
      def glob_for(logical_path, pattern)
        safe_pattern = SafeRelativePath.new(pattern, argument_name: 'pattern').to_s

        matches = directories_for(logical_path).flat_map do |path|
          next [] unless Dir.exist?(path)

          Dir.glob(File.join(path, safe_pattern)).select { |file| contained_existing_path?(file, path) }
        end
        unique = matches.uniq.sort
        count = unique.size
        cap = max_files_per_path
        warn_truncated("#{logical_path.inspect} #{safe_pattern.inspect}", count, cap) if count > cap
        unique.take(cap)
      end

      # Finds the first existing file under a logical Rails path.
      #
      # Missing paths return +nil+ without calling +File.realpath+. Existing
      # candidates are accepted only when their realpath stays inside the
      # resolved directory or the application root.
      #
      # @param logical_path [String] Rails path key, such as +"app/models"+
      # @param relative_file [String] file path relative to the resolved directory
      # @return [String, nil] absolute file path when found and contained
      # @raise [ArgumentError] when +relative_file+ is absolute or contains traversal segments
      def existing_file_for(logical_path, relative_file)
        safe_file = SafeRelativePath.new(relative_file, argument_name: 'relative_file').to_s

        directories_for(logical_path).each do |path|
          candidate = SafeJoin.new(path, safe_file).to_s
          return candidate if contained_existing_path?(candidate, path)
        end

        nil
      end

      # Converts an absolute file path under a logical Rails path into a stable
      # logical path for generated context.
      #
      # @param absolute_path [String] filesystem path to map
      # @param logical_path [String] Rails path key, such as +"app/models"+
      # @return [String] logical context path, root-relative path, or basename fallback
      def logical_file_path(absolute_path, logical_path:)
        path = File.expand_path(absolute_path.to_s)
        matching_root = matching_root_for(path, logical_path)

        return logical_path_from_root(path, matching_root, logical_path) if matching_root

        relative_to_root(path)
      end

      private

      def max_files_per_path
        configured = RailsAiBridge.configuration&.max_files_per_path
        configured.nil? ? Config::Introspection::DEFAULT_MAX_FILES_PER_PATH : Integer(configured)
      end

      # Logs that {#glob_for} dropped matches past the cap. Only the logical
      # path and the relative pattern are logged, never absolute paths, so the
      # app root stays out of logs. The pattern tells apart several calls on
      # the same logical path in one run.
      #
      # @param glob [String] logical path and relative pattern, e.g. +"app/views" "**/*"+
      # @param count [Integer] de-duplicated matches before truncation
      # @param cap [Integer] max_files_per_path in effect
      # @return [nil]
      def warn_truncated(glob, count, cap)
        self.class.warn_truncated('PathResolver#glob_for', glob, count, cap)
      end

      # Accepts an existing candidate only when its realpath stays inside the
      # resolved directory or the application root. Missing paths are not
      # realpathed. Regular files still go through +File.realpath+ so a
      # directory symlink under the configured path cannot leak outside.
      # Allowed roots are realpathed once per resolver instance.
      #
      # @param candidate [String] absolute candidate path
      # @param directory [String] resolved logical directory for this lookup
      # @return [Boolean] true when the file exists and is contained
      def contained_existing_path?(candidate, directory)
        return false unless File.exist?(candidate)

        real_path = File.realpath(candidate)
        path_inside_real_root?(real_path, directory) || path_inside_real_root?(real_path, @root)
      rescue Errno::ENOENT
        false
      end

      # Compares a resolved file path against the cached realpath of one allowed root.
      #
      # @param real_path [String] File.realpath of an existing candidate
      # @param root [String] resolved directory or application root
      # @return [Boolean] true when the file is inside this root
      def path_inside_real_root?(real_path, root)
        real_root = real_root_for(root)
        return false unless real_root

        real_path == real_root || real_path.start_with?("#{real_root}#{File::SEPARATOR}")
      end

      # @param root [String] resolved directory or application root
      # @return [String, nil] File.realpath of the root, or nil when missing
      def real_root_for(root)
        @real_roots ||= {}
        return @real_roots[root] if @real_roots.key?(root)

        @real_roots[root] = File.exist?(root) ? File.realpath(root) : nil
      rescue Errno::ENOENT
        @real_roots[root] = nil
      end

      def configured_paths_for(logical_path)
        configured_paths = @app.paths[logical_path]
        Array(configured_paths.to_a).flatten.compact
      rescue NoMethodError
        Array(configured_paths).flatten.compact
      rescue StandardError => error
        ConfiguredPathsError.new(logical_path, error).fallback
      end

      def matching_root_for(path, logical_path)
        directories_for(logical_path).sort_by { |dir| -dir.length }.find do |dir|
          path.start_with?("#{File.expand_path(dir)}#{File::SEPARATOR}")
        end
      end

      def logical_path_from_root(path, matching_root, logical_path)
        root_prefix = "#{File.expand_path(matching_root, @root)}#{File::SEPARATOR}"
        File.join(logical_path, path.delete_prefix(root_prefix))
      end

      def relative_to_root(path)
        return root_relative_path(path) if path_within_root?(path)

        File.basename(path)
      end

      def path_within_root?(path)
        path.start_with?(root_prefix)
      end

      def root_relative_path(path)
        path.delete_prefix(root_prefix)
      end

      def root_prefix
        "#{File.expand_path(@root)}#{File::SEPARATOR}"
      end
    end
  end
end
