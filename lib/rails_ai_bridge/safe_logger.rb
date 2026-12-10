# frozen_string_literal: true

module RailsAiBridge
  # Writes warnings to +Rails.logger+ when a Rails app with a logger is loaded,
  # and does nothing otherwise. Use it inside rescue blocks, so the logging
  # itself cannot raise NameError when the gem runs outside a Rails app.
  module SafeLogger
    # :reek:ManualDispatch -- checking Rails.respond_to? is the safe way to guard static mode
    # @return [Logger, nil] the Rails logger, or nil outside a booted Rails app
    def self.logger
      defined?(Rails) && Rails.respond_to?(:logger) ? Rails.logger : nil
    end

    # Never raises: callers log from rescue blocks, and a failing logger must
    # not skip the fallback that follows.
    #
    # @param message [String] the line to log; callers sanitize it first
    # @return [nil]
    def self.warn(message)
      logger&.warn(message)
      nil
    rescue StandardError
      nil
    end
  end
end
