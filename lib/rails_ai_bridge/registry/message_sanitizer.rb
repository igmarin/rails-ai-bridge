# frozen_string_literal: true

module RailsAiBridge
  module Registry
    # Redacts URLs, SSH URIs, file paths, and credential fields from error
    # messages before they are included in provider error results. Prevents
    # raw transport errors from leaking endpoints, query strings, file paths,
    # or credential values (tokens, passwords, API keys) into Doctor output.
    module MessageSanitizer
      # @param message [String] raw error message
      # @return [String] sanitized message with URLs, paths, and credentials redacted
      def self.sanitize(message)
        # scrub: an invalid byte (e.g. a Latin-1 file name in an Errno message) would make gsub raise.
        message.to_s.scrub
               .gsub(%r{[a-z][a-z0-9+.-]+://[^\s]+}i, '[redacted]')
               .gsub(/git@[^\s]+/, '[redacted]')
               .gsub(%r{(?<=\s|^|\(|'|"|`)/[A-Za-z0-9_.-]+(?:/[^\s]*)?}, '[redacted]')
               .gsub(/[A-Za-z]:\\[^\s]+/, '[redacted]')
               .gsub(/(?i:bearer\s+[^\s]+)/, '[redacted]')
               .gsub(/(?i:"(access_token|token|password|secret|api_key|apikey|authorization|auth_token)"\s*[:=]\s*"?[^",\s}]+)/, '[redacted]')
               .gsub(/(?i:(access_token|token|password|secret|api_key|apikey|authorization|auth_token)\s*[:=]\s*"?[^\s,}]+)/, '[redacted]')
               .gsub(/(?i:[A-Z0-9_]*(?:SECRET|PRIVATE|PASSWORD|CREDENTIAL|TOKEN|MASTER|ACCESS|API)[A-Z0-9_]*\s*[:=]\s*(?:"[^"]*"|[^\s,}]+))/, '[redacted]')
      end
    end
  end
end
