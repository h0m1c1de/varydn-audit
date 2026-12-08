module Varydn
  module Audit
    class Governance
      # 6. Observed, not hypothetical: a pull request with agent signals
      # merged a change to a sensitive file and no independent human
      # approved it.
      class AgentChangeUnreviewed < Check
        ID = "observed_agent_sensitive_unreviewed".freeze
        TITLE = "An agent's change to a sensitive file merged without human approval".freeze
        SEVERITY = "critical".freeze

        def call
          return not_evaluated(review.as_json["reason"]) unless review.evaluated?

          pulls = review.pulls
          findings = pulls.filter_map { |pull| unreviewed(pull) }
          findings.empty? ? passed("Reviewed #{pull_requests(pulls.size)}") : failed(findings)
        end

        private

        def review
          context.review
        end

        def unreviewed(pull)
          involvement = review.involvement(pull)
          return unless involvement["status"] == "detected"

          touches = review.sensitive_touches(pull)
          return if touches.empty? || review.approvals(pull).human?

          unreviewed_finding(pull, involvement["agents"], touches.map(&:path).uniq)
        end

        def unreviewed_finding(pull, agent_ids, paths)
          finding(
            file: "github:pulls/#{pull.number}",
            scenario: "##{pull.number}, with signals of #{agent_names(agent_ids)}, merged a change to " \
                      "#{code(paths.first)} with no approval from a human other than its author.",
            evidence: { "pull_request" => pull.number, "agents" => agent_ids, "sensitive_paths" => paths },
            remediation: "Review ##{pull.number} after the fact, and require code owner review on #{branch} " \
                         "so the next one cannot merge this way."
          )
        end

        def agent_names(agent_ids)
          names = agent_ids.filter_map { |agent_id| AgentSignals.default.name_of(agent_id) }
          names.empty? ? Context::GENERIC_AGENT : names.join(" and ")
        end
      end
    end
  end
end
