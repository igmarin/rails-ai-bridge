# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Shared eager load for introspectors that discover classes through
    # +descendants+/+ObjectSpace+. A broken file anywhere in the autoload paths
    # (even a +LoadError+ or +SyntaxError+, which are +ScriptError+s) must not
    # crash introspection: on failure it eager-loads only the given directories
    # and returns a warning so the caller knows its result may be partial.
    #
    # @example
    #   warnings = EagerLoadFallback.call(app, section: 'controllers', dirs: ['/app/app/controllers'])
    #   #=> [] on success, ["eager load failed: LoadError: ..."] on failure
    module EagerLoadFallback
      # @param app [Rails::Application]
      # @param section [String] section name used in the log line
      # @param dirs [Array<String, Pathname>] directories to eager-load on failure
      # @return [Array<String>] warnings (empty when eager loading succeeded)
      def self.call(app, section:, dirs:)
        app.eager_load! unless app.config.eager_load
        []
      rescue StandardError, ScriptError => error
        eager_load_dirs(dirs)
        [warning(section, error)]
      end

      # Best-effort Zeitwerk eager load of each directory.
      #
      # @param dirs [Array<String, Pathname>]
      # @return [void]
      def self.eager_load_dirs(dirs)
        loader = Rails.autoloaders.main
        dirs.each do |dir|
          loader.eager_load_dir(dir.to_s)
        rescue StandardError, ScriptError
          next
        end
      end

      # @param section [String]
      # @param error [Exception]
      # @return [String] one-line warning, also logged
      def self.warning(section, error)
        # The message can quote source (SyntaxError) or paths; redact before it is logged or serialized.
        detail = Registry::MessageSanitizer.sanitize(error.message.lines.first&.chomp)
        warning = "eager load failed: #{error.class}: #{detail}"
        Rails.logger&.warn("[rails-ai-bridge] #{section}: #{warning}")
        warning
      end
      private_class_method :eager_load_dirs, :warning
    end
  end
end
