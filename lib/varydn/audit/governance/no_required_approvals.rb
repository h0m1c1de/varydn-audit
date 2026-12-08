module Varydn
  module Audit
    class Governance
      # 3. Nothing requires an approving review before a change reaches the
      # default branch: no protection, no pull request, or zero approvals.
      class NoRequiredApprovals < Check
        ID = "no_required_approvals".freeze
        TITLE = "No approving review is required".freeze
        SEVERITY = "critical".freeze
        REQUIREMENT = ->(effective) { effective["pull_request"] && effective["required_approvals"].positive? }

        def call
          judge(REQUIREMENT) { unmet }
        end

        private

        def unmet
          finding(
            file: context.branch_location,
            scenario: "A change from #{agent} to #{code(context.example_path)} would reach #{branch} with zero " \
                      "human reviews, because #{why}.",
            evidence: { "effective" => context.protection["effective"] },
            remediation: "Require a pull request with at least one approving review on #{branch}, " \
                         "through a ruleset or branch protection."
          )
        end

        def why
          return context.unprotected_reason if context.unprotected_reason
          if context.protection.dig("effective", "pull_request")
            return "#{branch} requires a pull request but no approving review"
          end

          "#{branch} does not require a pull request, so a push reaches it directly"
        end
      end
    end
  end
end
