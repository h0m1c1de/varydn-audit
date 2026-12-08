module Varydn
  module Audit
    class Governance
      # 4. A bot approved a merged pull request, so an automated account's
      # approval is being counted as review.
      class BotApprovalObserved < Check
        ID = "bot_approval_observed".freeze
        TITLE = "A bot approved a merged pull request".freeze
        SEVERITY = "high".freeze

        def call
          review = context.review
          return not_evaluated(review.as_json["reason"]) unless review.evaluated?

          approved = bot_approvals(review)
          return passed("No bot approved any of #{pull_requests(review.pulls.size)}") if approved.empty?

          failed(approved.map { |login, numbers| approval(login, numbers) })
        end

        private

        def bot_approvals(review)
          review.pulls.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |pull, map|
            review.approvals(pull).bot_approvers.each { |login| map[login] << pull.number }
          end.sort.to_h
        end

        def approval(login, numbers)
          others = numbers.size > 1 ? " and #{numbers.size - 1} more" : ""
          finding(
            file: "github:pulls/#{numbers.first}",
            scenario: "#{login} approved ##{numbers.first}#{others}, so a PR from #{agent} touching " \
                      "#{code(context.example_path)} could be approved by a bot and merge with no human review.",
            evidence: { "bot" => login, "pull_requests" => numbers },
            remediation: "Remove #{login}'s ability to approve pull requests, and require code owner review, " \
                         "which counts only approvals from the people and teams CODEOWNERS names."
          )
        end
      end
    end
  end
end
