# frozen_string_literal: true

require 'bundler'

module RailsAiBridge
  class Doctor
    module Checkers
      # Reports whether the host bundle includes the security scanners
      # +brakeman+ and +bundler-audit+ (#369). Reads +Gemfile.lock+ only: no
      # network access and no scanner execution.
      class SecurityScannersChecker < BaseChecker
        SCANNERS = %w[brakeman bundler-audit].freeze
        NAME = 'Security scanners'

        # @return [Doctor::Check] +:pass+ when both are locked; +:warn+ when any is
        #   missing or the lockfile cannot be read
        def call
          missing = SCANNERS - locked_gem_names
          check(
            NAME,
            missing.empty?,
            pass: { message: "#{SCANNERS.join(' and ')} in Gemfile.lock" },
            fail: { status: :warn, message: "Not in Gemfile.lock: #{missing.join(', ')}",
                    fix: "Add #{missing.map { |gem| "`gem '#{gem}', require: false`" }.join(' and ')} " \
                         'to the :development group, then run them in CI' }
          )
        rescue StandardError => error
          new_check(name: NAME, status: :warn, message: "Could not read Gemfile.lock: #{error.message}",
                    fix: 'Run `bundle install` to generate it')
        end

        private

        # @return [Array<String>] gem names locked in the host +Gemfile.lock+
        def locked_gem_names
          lockfile = File.read(File.join(app.root, 'Gemfile.lock'))
          Bundler::LockfileParser.new(lockfile).specs.map(&:name)
        end
      end
    end
  end
end
