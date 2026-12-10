# frozen_string_literal: true

module RailsAiBridge
  class Doctor
    # Pluggable checks invoked by {Doctor#run}; each returns a {Doctor::Check}.
    module Checkers
      # Shared helpers for filesystem and configuration checks against a Rails app.
      class BaseChecker
        attr_reader :app

        # @param app [Rails::Application] host application under inspection
        # @return [void]
        def initialize(app)
          @app = app
        end

        # @raise [NotImplementedError] unless overridden in a concrete checker
        # @return [Doctor::Check]
        def call
          raise NotImplementedError, 'subclasses must implement #call'
        end

        private

        # Builds a {Doctor::Check} from a boolean condition and pass/fail option hashes.
        #
        # @param name [String] check display name
        # @param condition [Boolean] truthy uses +pass+ branch, falsy uses +fail+
        # @option pass [Symbol] :status (defaults to +:pass+ when merged)
        # @option pass [String] :message
        # @option pass [String, nil] :fix
        # @option fail [Symbol] :status (+:warn+ or +:fail+ typically)
        # @option fail [String] :message
        # @option fail [String, nil] :fix
        # @return [Doctor::Check]
        def check(name, condition, pass:, fail:)
          options = condition ? pass : fail
          default_pass_options = { status: :pass, fix: nil }
          final_options = { name: name }.merge(default_pass_options).merge(options)

          new_check(**final_options)
        end

        # Pass/fail check for one MCP tool. An unknown name in +excluded_tools+ makes the tool list
        # raise; that becomes a failed check here, so {Doctor#run} still runs every other check.
        # :reek:LongParameterList -- name, tool and the two texts each checker supplies
        #
        # @param name [String] check display name
        # @param tool_name [String] MCP tool name
        # @param pass_message [String]
        # @param fix [String] fix shown when the tool is not registered and +config.excluded_tools+ does not name it
        # @return [Doctor::Check]
        def tool_check(name, tool_name, pass_message:, fix:)
          check(name, tool_registered?(tool_name),
                pass: { message: pass_message },
                fail: { status: :fail, message: "#{tool_name} is not registered", fix: excluded_fix(tool_name) || fix })
        rescue ConfigurationError => error
          new_check(name: name, status: :fail, message: "MCP tool list could not be built: #{error.message}",
                    fix: 'Remove unknown names from `config.excluded_tools`')
        end

        # :reek:UtilityFunction -- reads global config, not checker state
        # @param tool_name [String] MCP tool name
        # @return [String, nil] how to re-enable the tool when +config.excluded_tools+ names it
        def excluded_fix(tool_name)
          return unless Array(RailsAiBridge.configuration.excluded_tools).map(&:to_s).include?(tool_name)

          "Remove `#{tool_name}` from `config.excluded_tools` to enable it"
        end

        # :reek:UtilityFunction -- reads the server's tool list and global config, not checker state
        # @param tool_name [String] MCP tool name
        # @return [Boolean] whether the MCP server registers it (honors +excluded_tools+ and +enable_data_tools+)
        def tool_registered?(tool_name)
          (RailsAiBridge::Server.builtin_tools + RailsAiBridge.configuration.additional_tools).any? { |tool| tool.tool_name == tool_name }
        end

        # @param name [String]
        # @param status [Symbol]
        # @param message [String]
        # @param fix [String, nil]
        # @return [Doctor::Check]
        def new_check(name:, status:, message:, fix:)
          RailsAiBridge::Doctor::Check.new(name: name, status: status, message: message, fix: fix)
        end
      end
    end
  end
end
