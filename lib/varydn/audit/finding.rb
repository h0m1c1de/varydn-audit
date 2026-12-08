module Varydn
  module Audit
    # One finding, in the shape of the console's ScanReport finding plus
    # `evidence`. Construction always redacts the excerpt, so there is no path
    # to a finding that carries a raw secret in it.
    #
    # `line` is nil for findings that have no line, such as branch protection.
    # `file` is then a location such as `github:branches/main`.
    Finding = Data.define(
      :rule_id, :category, :severity, :title, :file, :line,
      :excerpt, :remediation, :in_test_code, :occurrences, :evidence
    ) do
      def initialize(rule_id:, category:, severity:, title:, file:, excerpt:, remediation:,
                     line: nil, in_test_code: false, occurrences: 1, evidence: {}, secrets: [])
        super(
          rule_id:, category:, severity: severity.to_s, title:, file:, line:,
          excerpt: Redaction.excerpt(excerpt, secrets:), remediation:, in_test_code:, occurrences:,
          evidence: Finding.deep_freeze(evidence)
        )
        FindingValidation.validate!(self)
      end

      def self.deep_freeze(value)
        case value
        when Hash then value.to_h { |key, nested| [ key.to_s.freeze, deep_freeze(nested) ] }.freeze
        when Array then value.map { |nested| deep_freeze(nested) }.freeze
        else value.frozen? ? value : value.dup.freeze
        end
      end

      def fingerprint
        Redaction.fingerprint(rule_id, file, excerpt)
      end

      # Worst first, then by location. Ruby's sort is not stable, so the key
      # runs all the way down to the fingerprint to make the order total.
      def sort_key
        [ -Severity.rank(severity), file, line || 0, rule_id, excerpt, fingerprint ]
      end

      def as_json
        {
          "rule_id" => rule_id,
          "category" => category,
          "severity" => severity,
          "title" => title,
          "file" => file,
          "line" => line,
          "excerpt" => excerpt,
          "remediation" => remediation,
          "in_test_code" => in_test_code,
          "fingerprint" => fingerprint,
          "occurrences" => occurrences,
          "evidence" => evidence
        }
      end
    end

    # Limits mirror ScanReport::LIMITS in the console. Violations are bugs in a
    # check, so they raise rather than produce a report the console refuses.
    module FindingValidation
      RULE_ID = /\A[a-z0-9]+(?:[._][a-z0-9]+)*\z/
      LIMITS = { rule_id: 100, category: 60, title: 200, file: 1_024, excerpt: 2_000, remediation: 1_000 }.freeze

      module_function

      def validate!(finding)
        validate_strings!(finding)
        validate_rule_id!(finding.rule_id)
        validate_file!(finding.file)
        validate_counts!(finding)
        raise ArgumentError, "unknown severity: #{finding.severity.inspect}" unless Severity.valid?(finding.severity)
        raise ArgumentError, "in_test_code must be true or false" unless [ true, false ].include?(finding.in_test_code)
      end

      def validate_strings!(finding)
        LIMITS.each do |field, limit|
          value = finding.public_send(field)
          raise ArgumentError, "#{field} must be a string" unless value.is_a?(String)
          raise ArgumentError, "#{field} is longer than #{limit} characters" if value.length > limit
          raise ArgumentError, "#{field} is blank" if value.strip.empty? && !%i[excerpt remediation].include?(field)
        end
      end

      def validate_rule_id!(rule_id)
        return if rule_id.match?(RULE_ID)

        raise ArgumentError, "rule_id #{rule_id.inspect} must be lowercase words joined by dots or underscores"
      end

      # Absolute paths would put the operator's home directory into a report
      # that is handed to an auditor.
      def validate_file!(file)
        raise ArgumentError, "file #{file.inspect} must be relative to the repository" if file.start_with?("/", "~")
        raise ArgumentError, "file #{file.inspect} must not leave the repository" if file.split("/").include?("..")
      end

      def validate_counts!(finding)
        unless finding.line.nil? || (finding.line.is_a?(Integer) && finding.line.positive?)
          raise ArgumentError, "line must be nil or a positive integer"
        end
        return if finding.occurrences.is_a?(Integer) && finding.occurrences.positive?

        raise ArgumentError, "occurrences must be a positive integer"
      end
    end
  end
end
