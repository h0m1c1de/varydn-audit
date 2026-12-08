module Varydn
  module Audit
    # report.md: the readable form of a Report, for the buyer and the auditor.
    # Rendered only from the report's own data, so it carries exactly what
    # report.json carries and is already redacted. Text that came from the
    # repository or from GitHub goes into code spans, so it cannot inject
    # markdown. Every section renders, saying so when it found nothing or
    # could not be evaluated.
    class MarkdownReport
      SEVERITY_ORDER = Severity::LEVELS.reverse.freeze

      include Copy
      include Formatting
      include FindingSections
      include EvidenceSections

      def initialize(report)
        @report = report
        @view = ReportView.new(report)
      end

      def render
        [
          header, executive_summary, policy_checks, findings, sensitive_path_map, agent_inventory,
          pull_request_sample, control_mapping, limitations, manual_review_notes
        ].join("\n\n").concat("\n")
      end

      private

      attr_reader :report, :view

      def header
        <<~MARKDOWN.chomp
          # Agent governance assessment: #{code(report.root_name)}

          Assessed #{report.started_at.iso8601} by varydn-audit #{VERSION}.
          #{report.files_scanned} files read, #{report.files_skipped} skipped.
        MARKDOWN
      end

      def executive_summary
        [ "## Executive summary", finding_sentence, check_sentence, pull_sentence, severity_table, top_risks ]
          .compact.join("\n\n")
      end

      def finding_sentence
        counts = view.severity_counts
        breakdown = SEVERITY_ORDER.map { |level| "#{counts.fetch(level)} #{level}" }.join(", ")
        "#{count(report.findings.size, "finding")}: #{breakdown}."
      end

      def check_sentence
        return "The policy checks did not run." if view.checks.empty?

        tally = view.check_tally
        "Of #{view.checks.size} policy checks, #{tally.fetch("failed")} failed, #{tally.fetch("passed")} passed, " \
          "#{tally.fetch("not_evaluated")} could not be evaluated and #{tally.fetch("not_applicable")} did not apply."
      end

      def pull_sentence
        return "Merged pull requests were not read: #{view.pulls_reason}." unless view.pulls_evaluated?

        tally = view.pull_tally
        "#{count(tally.fetch(:read), "merged pull request")} read since #{view.window.fetch("since")[0, 10]}. " \
          "#{tally.fetch(:agent_involved)} showed agent involvement, #{tally.fetch(:without_human_approval)} " \
          "merged without a human approval, and #{tally.fetch(:unreviewed_sensitive)} of those touched a " \
          "sensitive path."
      end

      def severity_table
        counts = view.severity_counts
        rows = SEVERITY_ORDER.map { |level| [ level.capitalize, counts.fetch(level).to_s ] }
        table(%w[Severity Findings], [ *rows, [ "**Total**", "**#{report.findings.size}**" ] ])
      end

      def top_risks
        risks = view.top_risks
        return "No critical or high findings." if risks.empty?

        items = risks.each_with_index.map do |risk, index|
          "#{index + 1}. **#{risk.title}** (#{risk.severity}, #{count(risk.count, "finding")})"
        end
        [ "Highest risks:", "", *items ].join("\n")
      end

      def policy_checks
        return "## Policy checks\n\nNot evaluated." if view.checks.empty?

        rows = view.checks.map do |check|
          [ cell(check["title"]), CHECK_STATUS_LABELS.fetch(check["status"]), check_detail(check) ]
        end
        "## Policy checks\n\n#{table(%w[Check Status Detail], rows)}"
      end

      def check_detail(check)
        return count(check["findings"], "finding") if check["status"] == "failed"

        reason = check["reason"].to_s
        cell(reason.empty? ? reason : "#{reason[0].upcase}#{reason[1..]}.".sub(/\.\.\z/, "."))
      end

      def limitations
        [ "## Methodology and limitations", "", *LIMITATIONS.map { |limitation| "- #{limitation}" } ].join("\n")
      end

      # The operator's own words, as they wrote them.
      def manual_review_notes
        notes = report.notes.to_s.strip
        "## Manual review notes\n\n#{notes.empty? ? NO_NOTES : notes}"
      end
    end
  end
end
