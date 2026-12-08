require "json"

module Varydn
  module Audit
    # What changed between two assessments of a repository: findings new in
    # the later report, resolved since the earlier one, and persisting in
    # both, matched by fingerprint. Fingerprints leave out line numbers, so a
    # finding that only moved persists rather than resolving and reappearing.
    class ReportDiff
      Side = Data.define(:path, :root, :generated_at, :findings)

      attr_reader :old, :new

      def self.read(old_path, new_path)
        new(read_side(old_path), read_side(new_path))
      end

      def self.read_side(path)
        document = parse(path)
        unless document.is_a?(Hash) && document.dig("tool", "name") == Report::TOOL_NAME
          raise Error, "#{path} is not a varydn-audit report.json"
        end

        check_schema_version!(path, document["schema_version"])
        Side.new(path:, root: document.dig("scan", "root"), generated_at: document.dig("scan", "started_at"),
                 findings: findings_of(path, document["findings"]))
      end

      def self.findings_of(path, findings)
        well_formed = findings.is_a?(Array) && findings.all? do |finding|
          finding.is_a?(Hash) && finding["fingerprint"].is_a?(String) && Severity.valid?(finding["severity"])
        end
        raise Error, "#{path} has malformed findings" unless well_formed

        findings
      end

      def self.parse(path)
        JSON.parse(File.read(path, encoding: Encoding::UTF_8))
      rescue SystemCallError => error
        raise Error, "#{path} could not be read: #{error.message}"
      rescue JSON::ParserError
        raise Error, "#{path} is not JSON"
      end

      # A report from another schema version may fingerprint or name rules
      # differently, so comparing it would invent changes.
      def self.check_schema_version!(path, version)
        return if version == Report::SCHEMA_VERSION

        raise Error, "#{path} has schema_version #{version.inspect}, but this varydn-audit #{VERSION} compares " \
                     "schema_version #{Report::SCHEMA_VERSION} only. Assess both with the same version."
      end

      def initialize(old, new)
        @old = old
        @new = new
      end

      def added
        @added ||= sorted(new.findings.reject { |finding| old_fingerprints.include?(finding["fingerprint"]) })
      end

      def resolved
        @resolved ||= sorted(old.findings.reject { |finding| new_fingerprints.include?(finding["fingerprint"]) })
      end

      def persisting
        @persisting ||= sorted(new.findings.select { |finding| old_fingerprints.include?(finding["fingerprint"]) })
      end

      def same_repository?
        old.root == new.root
      end

      def as_json
        {
          "schema_version" => Report::SCHEMA_VERSION,
          "tool" => { "name" => Report::TOOL_NAME, "version" => VERSION },
          "reports" => { "old" => side_json(old), "new" => side_json(new) },
          "summary" => { "new" => added.size, "resolved" => resolved.size, "persisting" => persisting.size },
          "new" => added, "resolved" => resolved, "persisting" => persisting
        }
      end

      private

      def old_fingerprints
        @old_fingerprints ||= old.findings.to_set { |finding| finding["fingerprint"] }
      end

      def new_fingerprints
        @new_fingerprints ||= new.findings.to_set { |finding| finding["fingerprint"] }
      end

      def side_json(side)
        { "root" => side.root, "started_at" => side.generated_at, "findings" => side.findings.size }
      end

      # Worst first, then by location, as the reports themselves order them.
      def sorted(findings)
        findings.sort_by do |finding|
          [ -Severity.rank(finding["severity"]), finding["file"].to_s, finding["line"] || 0, finding["rule_id"],
            finding["excerpt"].to_s, finding["fingerprint"] ]
        end
      end
    end
  end
end
