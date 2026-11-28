module Varydn
  module Audit
    # Secret detection for agent configuration. The token rules, the generic
    # assignment rule and its filter are ported from varydn_cipher/rules.rs
    # unchanged, so both tools agree on what a secret is. Two rules are added:
    # credentials inside a URL, which agents are handed as database and MCP
    # endpoints, and literal values in env and headers blocks, whose key names
    # (`STRIPE_SECRET_KEY`) the generic rule's word boundaries miss.
    module Secrets
      ENTROPY_FLOOR = 3.0
      SUPPRESSION_MARKER = "varydn:ignore".freeze
      MINIMUM_LITERAL_LENGTH = 8
      SENSITIVE_KEY = /key|secret|token|passw|credential|auth|private/i

      INDIRECTION = [
        "ENV[", "ENV.", "env(", "process.env", "os.environ", "Rails.application.credentials",
        "<%=", "${", '#{', "Vault", "secretsmanager", "getenv"
      ].freeze

      PLACEHOLDERS = %w[
        change example placeholder your_ yourkey xxx todo fixme dummy sample test fake redacted insert none null
      ].freeze

      # Agent configuration is loaded into the model's context, so a secret in
      # it has been sent to the model provider every time an agent ran here.
      AGENT_CONTEXT = "Agent configuration is read into the model's context, so treat the value as disclosed " \
                      "to the model provider as well.".freeze

      Rule = Data.define(:id, :severity, :title, :remediation, :pattern, :redact, :refine) do
        # The first capture group is the secret when there is one, as for an
        # assignment, where the name is context and the value is sensitive.
        def find(line)
          match = pattern.match(line)
          return unless match

          sensitive = match[1] || match[0]
          sensitive if refine.nil? || refine.call(line, sensitive)
        end
      end

      Hit = Data.define(:rule, :line, :text, :sensitive) do
        def to_finding(path, secrets:)
          Finding.new(
            rule_id: rule.id, category: "secrets", severity: rule.severity, title: rule.title, file: path,
            line:, excerpt: text, remediation: "#{rule.remediation} #{AGENT_CONTEXT}", secrets:
          )
        end
      end

      module_function

      # Bits of entropy per character. A base64 key lands around 4.5, an
      # English sentence around 3.
      def entropy(value)
        return 0.0 if value.empty?

        value.bytes.tally.values.sum do |count|
          probability = count.fdiv(value.bytesize)
          -probability * Math.log2(probability)
        end
      end

      # Filters the heuristic rules, which would otherwise fire on every
      # `password: ENV["..."]` and every placeholder in an example file.
      def real_secret?(line, value)
        return false if INDIRECTION.any? { |marker| line.include?(marker) }
        return false if PLACEHOLDERS.any? { |marker| value.downcase.include?(marker) }

        entropy(value) >= ENTROPY_FLOOR
      end

      def scan(text)
        hits = text.each_line.with_index(1).flat_map do |line, number|
          next [] if line.include?(SUPPRESSION_MARKER)

          RULES.filter_map do |rule|
            sensitive = rule.find(line)
            Hit.new(rule:, line: number, text: line, sensitive:) if sensitive
          end
        end

        distinct(hits)
      end

      # Key and value pairs from env or headers blocks. A value that cannot be
      # located in the text still becomes a finding, without an excerpt.
      def literals(pairs, text)
        lines = text.lines

        hits = pairs.filter_map do |key, value|
          next unless literal_secret?(key, value)

          index = lines.index { |line| line.include?(value) }
          Hit.new(rule: ENV_LITERAL, line: index&.succ, text: index ? lines[index] : "", sensitive: value)
        end

        distinct(hits)
      end

      def literal_secret?(key, value)
        key.to_s.match?(SENSITIVE_KEY) && value.is_a?(String) &&
          value.length >= MINIMUM_LITERAL_LENGTH && real_secret?(value, value)
      end

      def overlapping?(first, second)
        first.line == second.line &&
          (first.sensitive.include?(second.sensitive) || second.sensitive.include?(first.sensitive))
      end

      # One finding per secret per line. Rules run most specific first, so a
      # GitHub token assigned to `token:` is reported as a GitHub token only.
      def distinct(hits)
        hits.sort_by { |hit| [ hit.line || 0, ORDER.fetch(hit.rule.id) ] }.each_with_object([]) do |hit, kept|
          kept << hit unless kept.any? { |other| overlapping?(other, hit) }
        end
      end
    end
  end
end
