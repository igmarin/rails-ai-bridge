# frozen_string_literal: true

require 'open3'
require 'timeout'

module RailsAiBridge
  module Introspectors
    # Compares local code intelligence indexes (CodeGraph, Graphify) with the
    # commit time of +git HEAD+. Shared by the doctor check and
    # +rails_explain_symbol+. Read-only: stats files and runs +git log+; never writes.
    #
    # @example
    #   freshness = IndexFreshness.new(Rails.root)
    #   freshness.status(:codegraph)                 #=> :fresh, :stale, :unknown, or :absent
    #   IndexFreshness.reindex_command(:codegraph)   #=> "codegraph index"
    class IndexFreshness
      # +marker+ decides presence; +file+ is the index whose mtime is compared
      # (falling back to +marker+ when absent).
      INDEXES = {
        codegraph: { marker: '.codegraph', file: '.codegraph/codegraph.db', reindex: 'codegraph index' },
        graphify: { marker: 'graphify-out/graph.json', file: 'graphify-out/graph.json', reindex: 'graphify extract .' }
      }.freeze

      GIT_TIMEOUT_SECONDS = 5

      # @param root [String, Pathname] application root
      # @return [Integer, nil] HEAD commit time in epoch seconds, or +nil+ outside a
      #   git repository or when +git+ is missing or fails (those failures are logged)
      # :reek:TooManyStatements -- run git with a timeout, parse or log, logged rescue
      def self.head_commit_epoch(root)
        stdout, stderr, status = Timeout.timeout(GIT_TIMEOUT_SECONDS) do
          Open3.capture3('git', 'log', '-1', '--format=%ct', chdir: root.to_s)
        end
        status.success? ? Integer(stdout.strip, 10) : log_git_failure(stderr)
      rescue StandardError => error
        log_git_failure("#{error.class}: #{error.message}")
      end

      # Logs a git failure; "not a git repository" is expected and stays silent.
      #
      # @param detail [String] git stderr or the rescued error
      # @return [nil]
      def self.log_git_failure(detail)
        return if detail.match?(/not a git repository/i)

        sanitized = Registry::MessageSanitizer.sanitize(detail.strip)
        Rails.logger&.warn("[rails-ai-bridge] index_freshness: git log failed: #{sanitized}")
        nil
      end
      private_class_method :log_git_failure

      # @param name [Symbol] +:codegraph+ or +:graphify+
      # @return [String] the shell command that rebuilds the index
      def self.reindex_command(name)
        INDEXES.fetch(name)[:reindex]
      end

      # @param root [String, Pathname] application root
      def initialize(root)
        @root = root.to_s
        @head_epoch = nil
        @head_loaded = false
      end

      # @param name [Symbol] +:codegraph+ or +:graphify+
      # @return [Symbol] +:absent+ (no index), +:unknown+ (no git HEAD to compare),
      #   +:stale+ (index older than HEAD's commit) or +:fresh+
      # :reek:TooManyStatements -- two guards and one comparison
      def status(name)
        indexed = indexed_epoch(name)
        return :absent unless indexed

        head = head_commit_epoch
        return :unknown unless head

        indexed < head ? :stale : :fresh
      end

      private

      # @param name [Symbol]
      # @return [Integer, nil] mtime of the index in epoch seconds, or +nil+ when absent
      def indexed_epoch(name)
        candidates = INDEXES.fetch(name).values_at(:file, :marker).map { |relative| File.join(@root, relative) }
        found = candidates.find { |full| File.exist?(full) }
        found && File.mtime(found).to_i
      end

      # @return [Integer, nil] memoized {IndexFreshness.head_commit_epoch} for this root
      def head_commit_epoch
        return @head_epoch if @head_loaded

        @head_loaded = true
        @head_epoch = self.class.head_commit_epoch(@root)
      end
    end
  end
end
