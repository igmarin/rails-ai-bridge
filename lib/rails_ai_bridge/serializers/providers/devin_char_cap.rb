# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module Providers
      # Devin's character cap, shared by {DevinSerializer} and {DevinRulesSerializer}.
      # Devin silently truncates rule files over 6,000 characters, so output is cut below that.
      module DevinCharCap
        # Maximum body length before truncation (buffer under Devin's 6K cap).
        MAX_CHARS = 5_800

        # @param content [String, nil] rendered body
        # @param suffix [String, nil] appended only when the body was cut
        # @return [String, nil] +content+ unchanged when nil or within {MAX_CHARS}, otherwise the cut body plus +suffix+
        def self.truncate(content, suffix: nil)
          return content if content.nil? || content.length <= MAX_CHARS

          "#{content[0...MAX_CHARS]}#{suffix}"
        end
      end
    end
  end
end
