# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module ContextSummary
      # Framework-aware test command text; never guesses RSpec for a non-RSpec app.
      module TestCommands
        extend self # rubocop:disable Style/ModuleFunction -- public methods must stay public when ContextSummary extends this module

        # Test command per framework value reported by the tests introspector.
        TEST_COMMANDS = { 'rspec' => 'bundle exec rspec', 'minitest' => 'bin/rails test' }.freeze

        # Returns the test command for this app's test framework.
        # Reads +context[:tests][:framework]+ (value returned by the tests introspector:
        # "rspec", "minitest" or "unknown"). Returns +nil+ when the key is absent, nil,
        # or unrecognised, so callers never guess RSpec for a non-RSpec app.
        #
        # @param context [Hash] full introspection hash
        # @return [String, nil] copy-pastable test command, or +nil+ when unknown
        def test_command(context)
          TEST_COMMANDS[context.dig(:tests, :framework).to_s.strip.downcase]
        end

        # Inline reference to the test command for use inside a sentence.
        #
        # @param context [Hash] full introspection hash
        # @return [String] backticked command, or a pointer to +rails_get_test_info+
        def test_command_reference(context)
          command = test_command(context)
          command ? "`#{command}`" : "the test suite (#{unknown_test_command_hint})"
        end

        # Hint used instead of a guessed command when the framework is unknown.
        #
        # @return [String]
        def unknown_test_command_hint
          'confirm the command via `rails_get_test_info` or the CI config'
        end

        # Bullet for a "## Commands" section.
        #
        # @param context [Hash] full introspection hash
        # @return [String] markdown list item
        def test_command_list_item(context)
          command = test_command(context)
          command ? "- `#{command}` — run tests" : "- Tests: #{unknown_test_command_hint}"
        end
      end
      private_constant :TestCommands
    end
  end
end
