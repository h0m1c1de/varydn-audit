module Varydn
  module Audit
    class MarkdownReport
      # The findings, worst first, one block each.
      module FindingSections
        private

        # Findings arrive worst first, so a heading is emitted wherever the
        # severity changes and numbering runs through the whole list.
        def findings
          return "## Findings by severity\n\nNo findings at any severity." if report.findings.empty?

          blocks = report.findings.each_with_index.flat_map do |finding, index|
            [ severity_heading(index), finding_block(finding, index + 1) ].compact
          end

          [ "## Findings by severity", *blocks ].join("\n\n")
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
            view.finding_scope(finding)&.then { |scope| "- Scope: #{scope}" },
            ("- Occurrences: #{finding.occurrences}" if finding.occurrences > 1),
            ("- Remediation: #{finding.remediation}" unless finding.remediation.strip.empty?)
          ].compact
        end
      end
    end
  end
end
