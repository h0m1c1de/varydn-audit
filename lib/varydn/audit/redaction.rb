require "digest"

module Varydn
  module Audit
    # Ported from varydn_cipher/scanner.rs (`redact`, `fingerprint`) so the two
    # tools fingerprint a finding the same way and the console can track both.
    module Redaction
      EXCERPT_LIMIT = 200
      TRUNCATION_MARKER = "...".freeze
      VISIBLE_PREFIX = 4
      MAX_MASK = 16

      # Below this length, four visible characters are too large a share of the
      # value. The Rust scanner always keeps four; its rules only match long
      # tokens, but a password in an agent config can be eight characters.
      PREFIX_MINIMUM_LENGTH = 12

      module_function

      # Trims the line, masks every secret in it, then truncates. Masking runs
      # before truncation so a secret straddling the cut is never half exposed.
      def excerpt(line, secrets: [])
        truncate(mask_all(line.to_s.scrub.strip, secrets))
      end

      # Longest first, so a secret that contains another is masked whole.
      def mask_all(text, secrets)
        Array(secrets).map(&:to_s).reject(&:empty?).uniq
                      .sort_by { |secret| -secret.length }
                      .reduce(text) { |masked, secret| masked.gsub(secret, mask(secret)) }
      end

      def truncate(text)
        return text if text.length <= EXCERPT_LIMIT

        "#{text[0, EXCERPT_LIMIT - TRUNCATION_MARKER.length]}#{TRUNCATION_MARKER}"
      end

      def mask(secret)
        prefix = secret.length >= PREFIX_MINIMUM_LENGTH ? secret[0, VISIBLE_PREFIX] : ""
        "#{prefix}#{"*" * [ secret.length - prefix.length, MAX_MASK ].min}"
      end

      # Excludes the line number on purpose: code moves, and a finding three
      # lines lower is the same finding. Built from the redacted excerpt, so a
      # stored fingerprint is not an oracle for the secret.
      def fingerprint(rule_id, file, excerpt)
        Digest::SHA256.hexdigest([ rule_id, file, excerpt ].join("\0"))
      end
    end
  end
end
