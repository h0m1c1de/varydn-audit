module Varydn
  module Audit
    class ReportView
      # The sentences both formats print, as plain text. Each renderer
      # escapes them for its own format.
      module Prose
        # A finding that stands for a set of files names one of them as its
        # location; the evidence holds how many there are and lists a few.
        SCOPES = {
          "unowned_count" => [ "unowned_files", "Files in this category without a code owner" ],
          "undenied_count" => [ "undenied_files", "Files in this category that no deny rule names" ]
        }.freeze

        def count(number, noun)
          "#{number} #{noun}#{"s" unless number == 1}"
        end

        def summary_sentences
          [ finding_sentence, check_sentence, pull_sentence ]
        end

        # A failed check gives its finding count; any other its reason, as a
        # sentence.
        def check_detail(check)
          return count(check["findings"], "finding") if check["status"] == "failed"

          reason = check["reason"].to_s.strip
          return reason if reason.empty?

          "#{reason[0].upcase}#{reason[1..]}#{"." unless reason.end_with?(".")}"
        end

        def finding_scope(finding)
          count_key, (list_key, label) = SCOPES.find { |key, _| finding.evidence.key?(key) }
          return unless count_key

          total = finding.evidence.fetch(count_key)
          listed = finding.evidence.fetch(list_key).size
          "#{label}: #{total}.#{" report.json lists the first #{listed}." if total > listed}"
        end

        def window_sentence
          capped = " The cap was reached, so older merges in the window were not read." if window["reached_max_pulls"]
          "Pull requests merged into the default branch since #{window["since"][0, 10]}, newest first, " \
            "at most #{window["max_pulls"]}.#{capped}"
        end

        private

        def finding_sentence
          breakdown = Severity::LEVELS.reverse.map { |level| "#{severity_counts.fetch(level)} #{level}" }.join(", ")
          "#{count(report.findings.size, "finding")}: #{breakdown}."
        end

        def check_sentence
          return "The policy checks did not run." if checks.empty?

          tally = check_tally
          "Of #{checks.size} policy checks, #{tally.fetch("failed")} failed, #{tally.fetch("passed")} passed, " \
            "#{tally.fetch("not_evaluated")} could not be evaluated and #{tally.fetch("not_applicable")} did not " \
            "apply."
        end

        def pull_sentence
          return "Merged pull requests were not read: #{pulls_reason}." unless pulls_evaluated?

          tally = pull_tally
          "#{count(tally.fetch(:read), "merged pull request")} read since #{window.fetch("since")[0, 10]}. " \
            "#{tally.fetch(:agent_involved)} showed agent involvement, #{tally.fetch(:without_human_approval)} " \
            "merged without a human approval, and #{tally.fetch(:unreviewed_sensitive)} of those touched a " \
            "sensitive path."
        end
      end
    end
  end
end
