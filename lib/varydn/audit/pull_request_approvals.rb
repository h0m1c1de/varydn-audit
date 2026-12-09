module Varydn
  module Audit
    # Who approved a merged pull request, and whether it still counted when
    # it merged, read the way GitHub reads reviews: each reviewer's latest
    # approving, change-requesting or dismissing review is their decision,
    # and a comment changes nothing.
    #
    # An approver is a bot (an automated account), self (the pull request's
    # author, or the author of a commit that credits an agent, approving
    # their own work), contributor (a person who pushed commits to someone
    # else's pull request: they reviewed everyone's work but their own) or
    # human. A human or a contributor approval is a human review of the
    # pull request's author and of any agent. An approval of a commit other
    # than the one that merged predates the last commit: whatever was
    # pushed after it was not reviewed.
    class PullRequestApprovals
      DECISIONS = %w[APPROVED CHANGES_REQUESTED DISMISSED].freeze
      INDEPENDENT = %w[human contributor].freeze

      Approval = Data.define(:reviewer, :approver_class, :commit_id, :current) do
        def as_json
          { "reviewer" => reviewer, "class" => approver_class, "commit_id" => commit_id, "current" => current }
        end
      end

      def initialize(pull, agent_signals:)
        @pull = pull
        @agent_signals = agent_signals
      end

      def approvals
        @approvals ||= decisions.select { |review| review.state == "APPROVED" }.map do |review|
          Approval.new(reviewer: review.reviewer, approver_class: approver_class(review),
                       commit_id: review.commit_id, current: review.commit_id == last_commit)
        end
      end

      def human?
        approvals.any? { |approval| INDEPENDENT.include?(approval.approver_class) }
      end

      def current_human?
        approvals.any? { |approval| INDEPENDENT.include?(approval.approver_class) && approval.current }
      end

      def bot_approvers
        approvals.select { |approval| approval.approver_class == "bot" }.map(&:reviewer)
      end

      def stale
        approvals.reject(&:current)
      end

      private

      # The latest decision per reviewer, in the order GitHub returned them.
      def decisions
        @pull.reviews.select { |review| DECISIONS.include?(review.state) }
             .group_by(&:reviewer).values.map(&:last)
             .sort_by { |review| [ review.submitted_at.to_s, review.reviewer ] }
      end

      def approver_class(review)
        return "bot" if @agent_signals.bot?(review.reviewer, review.reviewer_type)
        return "self" if review.reviewer == @pull.author || agent_operators.include?(review.reviewer)
        return "contributor" if contributors.include?(review.reviewer)

        "human"
      end

      def contributors
        @contributors ||= @pull.commits.filter_map(&:author).uniq
      end

      def agent_operators
        @agent_operators ||= @pull.commits.select { |commit| @agent_signals.agent_co_authored?(commit) }
                                  .filter_map(&:author).uniq
      end

      def last_commit
        @pull.head_sha || @pull.commits.last&.sha
      end
    end
  end
end
