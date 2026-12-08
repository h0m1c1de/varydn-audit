module Varydn
  module Audit
    class Governance
      # 7. An approval survives later pushes, so what merges is not what was
      # approved. Moot where no approval is required at all.
      class StaleApprovalsKept < Check
        ID = "stale_approvals_not_dismissed".freeze
        TITLE = "Approvals survive later pushes".freeze
        SEVERITY = "high".freeze
        REQUIREMENT = ->(effective) { effective["dismiss_stale_reviews"] || effective["last_push_approval"] }

        def call
          state, reason = context.requirement(&NoRequiredApprovals::REQUIREMENT)
          return not_evaluated(reason) if state == :unknown
          return not_applicable("#{branch} requires no approval to keep") if state == :unmet

          judge(REQUIREMENT) { unmet }
        end

        private

        def unmet
          finding(
            file: context.branch_location,
            scenario: "A PR from #{agent} could be approved, then pushed to again: the change to " \
                      "#{code(context.example_path)} would merge on the earlier approval, because #{branch} " \
                      "neither dismisses stale approvals nor requires approval of the most recent push.",
            remediation: "Turn on \"Dismiss stale pull request approvals when new commits are pushed\" or " \
                         "\"Require approval of the most recent reviewable push\" for #{branch}."
          )
        end
      end
    end
  end
end
