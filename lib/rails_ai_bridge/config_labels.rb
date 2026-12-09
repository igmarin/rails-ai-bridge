# frozen_string_literal: true

module RailsAiBridge
  # Human-readable text for +:config+ introspection facts, shared by +rails_get_config+ and the
  # context-file config formatter so the two never word them differently.
  module ConfigLabels
    # Plain-text rendering of +:timezone_confirmed+ (#342). +nil+ (key absent) renders nothing.
    # @return [Hash{Boolean => String}]
    TIMEZONE_CONFIRMED = {
      true => 'yes, Time.zone matches config.time_zone at runtime',
      false => 'no, configured value only'
    }.freeze
  end
end
