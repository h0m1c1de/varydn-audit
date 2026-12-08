module Varydn
  module Audit
    # report.md: the readable form of a Report, for the buyer and the auditor.
    # Rendered only from the report's own data, so it carries exactly what
    # report.json carries and is already redacted. Text that came from the
    # repository goes into code spans, so it cannot inject markdown.
    class MarkdownReport
      SEVERITY_ORDER = Severity::LEVELS.reverse.freeze

      include Copy

      def initialize(report)
        @report = report
      end

      def render
        [ header, summary, findings, inventory, *not_evaluated, limitations ].join("\n\n").concat("\n")
      end

      private

      attr_reader :report

      def header
        <<~MARKDOWN.chomp
          # Agent governance assessment: #{code(report.root_name)}

          Assessed #{report.started_at.iso8601} by varydn-audit #{VERSION}.
          #{report.files_scanned} files read, #{report.files_skipped} skipped.
        MARKDOWN
      end

      def summary
        counts = report.summary
        rows = SEVERITY_ORDER.map { |level| "| #{level.capitalize} | #{counts.fetch(level)} |" }

        total = "| **Total** | **#{counts.fetch("total")}** |"
        [ "## Summary", "", "| Severity | Findings |", "| --- | --- |", *rows, total ].join("\n")
      end

      # Findings arrive worst first, so a heading is emitted wherever the
      # severity changes and numbering runs through the whole list.
      def findings
        return "## Findings\n\nNo findings at any severity." if report.findings.empty?

        blocks = report.findings.each_with_index.flat_map do |finding, index|
          [ severity_heading(index), finding_block(finding, index + 1) ].compact
        end

        [ "## Findings", *blocks ].join("\n\n")
      end

      def severity_heading(index)
        severity = report.findings[index].severity
        "### #{severity.capitalize}" if index.zero? || report.findings[index - 1].severity != severity
      end

      def finding_block(finding, number)
        [ "#### #{number}. #{finding.title}", "", *finding_details(finding) ].join("\n")
      end

      def finding_details(finding)
        location = finding.line ? "#{finding.file}:#{finding.line}" : finding.file

        [ "- Rule: #{code(finding.rule_id)}", "- Location: #{code(location)}", *optional_details(finding) ]
      end

      def optional_details(finding)
        [
          ("- Excerpt: #{code(finding.excerpt)}" unless finding.excerpt.strip.empty?),
          ("- Occurrences: #{finding.occurrences}" if finding.occurrences > 1),
          ("- Remediation: #{finding.remediation}" unless finding.remediation.strip.empty?)
        ].compact
      end

      def inventory
        configuration = report.agent_configuration

        body = case configuration.fetch("status")
               when "none_found" then "No agent configuration was found in the repository."
               when "not_evaluated" then "Not evaluated."
               else inventory_table(configuration.fetch("files"))
               end

        "## Agent configuration inventory\n\n#{body}"
      end

      def inventory_table(files)
        rows = files.map do |file|
          "| #{KIND_LABELS.fetch(file["kind"])} | #{cell(code(file["path"]))} | #{file_note(file)} |"
        end

        [ "| Kind | Path | Notes |", "| --- | --- | --- |", *rows ].join("\n")
      end

      def file_note(file)
        return cell("Could not be parsed: #{code(file["error"])}") unless file["parsed"]
        return "Parsed" unless file["kind"] == "codeowners"

        file["summary"]["effective"] ? "Effective" : "Ignored by GitHub, another CODEOWNERS takes precedence"
      end

      def not_evaluated
        NOT_EVALUATED.map { |section, reason| "## #{section}\n\n#{reason}" }
      end

      def limitations
        [ "## Methodology and limitations", "", *LIMITATIONS.map { |limitation| "- #{limitation}" } ].join("\n")
      end

      # A code span fenced with one more backtick than the longest run inside
      # it, padded when the text starts or ends with a backtick.
      def code(text)
        text = text.to_s.gsub(/\s*\n\s*/, " ").strip
        fence = "`" * (text.scan(/`+/).map(&:length).max.to_i + 1)
        padding = text.start_with?("`") || text.end_with?("`") ? " " : ""
        "#{fence}#{padding}#{text}#{padding}#{fence}"
      end

      # GitHub tables split on a pipe even inside a code span.
      def cell(text)
        text.gsub("|", "\\|")
      end
    end
  end
end
