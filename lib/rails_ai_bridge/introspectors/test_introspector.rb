# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Discovers test infrastructure: framework, factories/fixtures,
    # system tests, helpers, CI config, coverage.
    class TestIntrospector
      attr_reader :app

      # @param app [Rails::Application] the Rails application to introspect
      def initialize(app)
        @app = app
      end

      # Discovers test infrastructure: framework (rspec/minitest), factories,
      # fixtures, system tests, helpers, VCR cassettes, CI config, and coverage.
      #
      # @return [Hash] with +:framework+, +:factories+, +:fixtures+,
      #   +:system_tests+, +:test_helpers+, +:vcr_cassettes+, +:ci_config+,
      #   and +:coverage+ on success (+:test_helpers+ is capped at
      #   +max_files_per_path+); +{ error: String }+ on any rescued
      #   +StandardError+
      def call
        {
          framework: detect_framework,
          factories: detect_factories,
          fixtures: detect_fixtures,
          system_tests: detect_system_tests,
          test_helpers: detect_test_helpers,
          vcr_cassettes: detect_vcr,
          ci_config: detect_ci,
          coverage: detect_coverage
        }
      rescue StandardError => error
        { error: error.message }
      end

      private

      def root
        app.root.to_s
      end

      def detect_framework
        if Dir.exist?(File.join(root, 'spec'))
          'rspec'
        elsif Dir.exist?(File.join(root, 'test'))
          'minitest'
        else
          'unknown'
        end
      end

      def detect_factories
        dirs = [
          File.join(root, 'spec/factories'),
          File.join(root, 'test/factories')
        ]

        dirs.each do |dir|
          next unless Dir.exist?(dir)

          count = Dir.glob(File.join(dir, '**/*.rb')).size
          return { location: dir.sub("#{root}/", ''), count: count } if count.positive?
        end

        nil
      end

      def detect_fixtures
        dirs = [
          File.join(root, 'spec/fixtures'),
          File.join(root, 'test/fixtures')
        ]

        dirs.each do |dir|
          next unless Dir.exist?(dir)

          count = Dir.glob(File.join(dir, '**/*.yml')).size
          return { location: dir.sub("#{root}/", ''), count: count } if count.positive?
        end

        nil
      end

      def detect_system_tests
        dirs = [
          File.join(root, 'spec/system'),
          File.join(root, 'test/system')
        ]

        dirs.filter_map do |dir|
          next unless Dir.exist?(dir)

          count = Dir.glob(File.join(dir, '**/*.rb')).size
          { location: dir.sub("#{root}/", ''), count: count } if count.positive?
        end.first
      end

      def detect_test_helpers
        matches = test_helper_files
        cap = max_files_per_path
        PathResolver.warn_truncated(
          'TestIntrospector#detect_test_helpers "spec/support + test/helpers" "**/*.rb"', matches.size, cap
        )
        matches.take(cap)
      end

      def test_helper_files
        dirs = [
          File.join(root, 'spec/support'),
          File.join(root, 'test/helpers')
        ]

        dirs.flat_map { |dir| test_helper_files_for(dir) }.sort
      end

      def test_helper_files_for(dir)
        return [] unless Dir.exist?(dir)

        Dir.glob(File.join(dir, '**/*.rb')).map { |file_path| file_path.sub("#{root}/", '') }
      end

      # Same cap as PathResolver#max_files_per_path; the shared default lives in
      # {Config::Introspection::DEFAULT_MAX_FILES_PER_PATH}. Only the file list
      # is capped; the +count+ values elsewhere stay exact.
      def max_files_per_path
        configured = RailsAiBridge.configuration&.max_files_per_path
        configured.nil? ? Config::Introspection::DEFAULT_MAX_FILES_PER_PATH : Integer(configured)
      end

      def detect_vcr
        dirs = [
          File.join(root, 'spec/cassettes'),
          File.join(root, 'spec/vcr_cassettes'),
          File.join(root, 'test/cassettes'),
          File.join(root, 'test/vcr_cassettes')
        ]

        dirs.each do |dir|
          next unless Dir.exist?(dir)

          count = Dir.glob(File.join(dir, '**/*.yml')).size
          return { location: dir.sub("#{root}/", ''), count: count } if count.positive?
        end

        nil
      end

      def detect_ci
        configs = []
        configs << 'github_actions' if Dir.exist?(File.join(root, '.github/workflows'))
        configs << 'circleci' if File.exist?(File.join(root, '.circleci/config.yml'))
        configs << 'gitlab_ci' if File.exist?(File.join(root, '.gitlab-ci.yml'))
        configs << 'travis' if File.exist?(File.join(root, '.travis.yml'))
        configs
      end

      def detect_coverage
        gemfile_lock = File.join(root, 'Gemfile.lock')
        return nil unless File.exist?(gemfile_lock)

        content = File.read(gemfile_lock)
        return 'reek' if content.include?('reek (')

        nil
      rescue StandardError
        nil
      end
    end
  end
end
