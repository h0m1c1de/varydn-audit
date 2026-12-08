module Varydn
  module Audit
    class Governance
      # 2. CODEOWNERS names reviewers, but nothing makes their approval a
      # condition of merging.
      class CodeOwnerReviewNotRequired < Check
        ID = "code_owner_review_not_required".freeze
        TITLE = "Code owner review is not required".freeze
        SEVERITY = "high".freeze
        REQUIREMENT = ->(effective) { effective["code_owner_review"] }

        def call
          return not_applicable("The repository has no CODEOWNERS file") unless context.codeowners

          judge(REQUIREMENT) { unmet }
        end

        private

        def unmet
          codeowners = context.codeowners.path
          finding(
            file: context.branch_location,
            scenario: "A PR from #{agent} touching #{code(owned_path)} would merge without its code owners' " \
                      "review, because #{branch} does not require code owner review; #{codeowners} only requests it.",
            evidence: { "codeowners" => codeowners },
            remediation: "Turn on \"Require review from Code Owners\" in the ruleset or branch protection " \
                         "for #{branch}."
          )
        end

        def owned_path
          context.sensitive_files.values.flatten.find { |file| context.codeowners.owned?(file) } ||
            context.example_path
        end
      end
    end
  end
end
