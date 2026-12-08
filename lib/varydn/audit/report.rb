require "json"
require "time"

module Varydn
  module Audit
    # The JSON envelope. Same top-level shape as varydn_cipher's ScanReport
    # (schema_version, tool, scan, summary, findings) so the console reads both.
    class Report
      SCHEMA_VERSION = 1
      TOOL_NAME = "varydn-audit".freeze

      NOT_EVALUATED = { "status" => "not_evaluated", "files" => [] }.freeze
      GITHUB_NOT_EVALUATED = { "status" => "not_evaluated", "reason" => "GitHub was not read" }.freeze
      PULL_REQUESTS_NOT_EVALUATED = GITHUB_NOT_EVALUATED
      SENSITIVE_PATHS_NOT_EVALUATED = { "status" => "not_evaluated", "entries" => [], "problems" => [] }.freeze

      attr_reader :root_name, :findings, :started_at, :finished_at, :files_scanned, :skipped, :agent_configuration,
                  :github, :pull_requests, :checks, :sensitive_paths, :notes

      # Only the directory name of the root is kept. The full path names the
      # operator's home directory and differs between machines.
      def initialize(root:, findings:, started_at:, finished_at:, files_scanned: 0, skipped: {},
                     agent_configuration: NOT_EVALUATED, github: GITHUB_NOT_EVALUATED,
                     pull_requests: PULL_REQUESTS_NOT_EVALUATED, checks: [],
                     sensitive_paths: SENSITIVE_PATHS_NOT_EVALUATED, notes: nil)
        raise ArgumentError, "finished_at is before started_at" if finished_at < started_at

        @root_name = Pathname(root).basename.to_s
        @findings = collapse(findings).freeze
        @started_at = started_at.utc
        @finished_at = finished_at.utc
        @files_scanned = files_scanned
        @skipped = every_skip_reason(skipped)
        @agent_configuration = agent_configuration
        @github = github
        @pull_requests = pull_requests
        @checks = checks
        @sensitive_paths = sensitive_paths
        @notes = notes
      end

      def files_skipped
        skipped.values.sum
      end

      def fails?(threshold)
        findings.any? { |finding| Severity.at_least?(finding.severity, threshold) }
      end

      def summary
        tally = findings.group_by(&:severity).transform_values(&:size)

        Severity::LEVELS.to_h { |level| [ level, tally.fetch(level, 0) ] }.merge(
          "total" => findings.size,
          "by_category" => findings.group_by(&:category).transform_values(&:size).sort.to_h
        )
      end

      # Every control in the mapping, with the findings relevant to it. A
      # control with none is listed too, so the reader sees what was looked
      # for as well as what was found.
      def controls(mapping: ControlMapping.default)
        mapping.controls.values.map do |control|
          related = findings.select { |finding| mapping.for(finding.rule_id).include?(control) }
          control.as_json.merge("findings" => related.size, "rules" => related.map(&:rule_id).uniq.sort)
        end
      end

      def as_json
        {
          "schema_version" => SCHEMA_VERSION,
          "tool" => { "name" => TOOL_NAME, "version" => VERSION },
          "scan" => {
            "root" => root_name,
            "started_at" => started_at.iso8601,
            "finished_at" => finished_at.iso8601,
            "files_scanned" => files_scanned,
            "files_skipped" => files_skipped,
            "skipped" => skipped
          },
          "summary" => summary,
          **sections,
          "findings" => findings.map(&:as_json)
        }
      end

      def to_json(*)
        "#{JSON.pretty_generate(as_json)}\n"
      end

      private

      def sections
        {
          "agent_configuration" => agent_configuration, "github" => github, "pull_requests" => pull_requests,
          "checks" => checks, "sensitive_paths" => sensitive_paths, "controls" => controls, "notes" => notes
        }
      end

      def every_skip_reason(skipped)
        unknown = skipped.keys - Repository::SKIP_REASONS
        raise ArgumentError, "unknown skip reasons: #{unknown.join(", ")}" if unknown.any?

        Repository::SKIP_REASONS.to_h { |reason| [ reason, skipped.fetch(reason, 0) ] }.freeze
      end

      # Identical lines share a fingerprint by construction. They are reported
      # once, at the first location, with the count in `occurrences`, so a
      # consumer keyed on the fingerprint agrees with the summary.
      def collapse(findings)
        findings.sort_by(&:sort_key).each_with_object({}) do |finding, collapsed|
          existing = collapsed[finding.fingerprint]
          collapsed[finding.fingerprint] =
            existing ? existing.with(occurrences: existing.occurrences + finding.occurrences) : finding
        end.values
      end
    end
  end
end
