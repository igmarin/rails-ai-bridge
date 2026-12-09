# frozen_string_literal: true

module RailsAiBridge
  class Doctor
    module Checkers
      # Surfaces +context[:warnings]+ from introspection (#373), such as an
      # eager load that failed on a broken file and left the model or
      # controller list partial.
      class IntrospectionWarningsChecker < BaseChecker
        NAME = 'Introspection warnings'

        # @return [Doctor::Check] +:pass+ when introspection reported no warnings;
        #   +:warn+ when it did or could not run
        def call
          warnings = Array(ContextProvider.fetch(app)[:warnings])
          check(
            NAME,
            warnings.empty?,
            pass: { message: 'Introspection completed without warnings' },
            fail: { status: :warn, message: warnings.join('; '),
                    fix: 'Fix the file named in the warning (try `bin/rails zeitwerk:check`), then run `rails ai:bridge`' }
          )
        rescue StandardError => error
          new_check(name: NAME, status: :warn, message: "Introspection failed: #{error.message}",
                    fix: 'Run `rails ai:inspect` to see the error')
        end
      end
    end
  end
end
