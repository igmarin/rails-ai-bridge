# frozen_string_literal: true

require 'pathname'

module RailsAiBridge
  class RubydexAdapter
    # Validates a configured rubydex index path against the project root so
    # the persisted index can never be written outside the project.
    module IndexPath
      # Resolves and validates a configured index path against +root+.
      #
      # Accepts the path only when it is +root+ itself or a strict descendant
      # (separated by +File::SEPARATOR+), preventing sibling-path bypasses such
      # as +/tmp/root-evil+ matching a prefix check against +/tmp/root+.
      #
      # @param root [String] project root directory
      # @param configured [String, nil] raw configured path (relative or absolute)
      # @return [String, nil] cleaned absolute path, or +nil+ if unsafe/absent
      # :reek:TooManyStatements -- resolve, realpath and containment check
      def self.sanitize(root, configured)
        return nil unless configured

        root_pn     = Pathname(root).realpath
        resolved_pn = root_pn.join(configured).expand_path

        target_pn = nearest_existing_realpath(resolved_pn)
        return nil unless target_pn

        inside_root = target_pn == root_pn ||
                      target_pn.to_s.start_with?(root_pn.to_s + File::SEPARATOR)

        inside_root ? resolved_pn.to_s : nil
      end

      # Real path of +path+ or of its nearest existing ancestor, so symlinks
      # are resolved even when the index directory does not exist yet.
      #
      # @param path [Pathname]
      # @return [Pathname, nil] +nil+ when the path vanishes mid-resolution
      def self.nearest_existing_realpath(path)
        path = path.parent until path.exist? || path.root?
        path.realpath
      rescue Errno::ENOENT
        nil
      end
      private_class_method :nearest_existing_realpath
    end
    private_constant :IndexPath
  end
end
