module Varydn
  module Audit
    class Governance
      # 8. Nothing automated has to pass before a change merges.
      class NoRequiredStatusChecks < Check
        ID = "no_required_status_checks".freeze
        TITLE = "No status checks are required".freeze
        SEVERITY = "medium".freeze
        REQUIREMENT = ->(effective) { effective["status_checks"].any? }

        def call
          judge(REQUIREMENT) { unmet }
        end

        private

        def unmet
          finding(
            file: context.branch_location,
            scenario: "A PR from #{agent} touching #{code(context.example_path)} would merge with failing tests " \
                      "or scans, because #{context.unprotected_reason || "#{branch} requires no status checks"}.",
            remediation: "Require the CI jobs that test and scan the code as status checks on #{branch}."
          )
        end
      end
    end
  end
end
