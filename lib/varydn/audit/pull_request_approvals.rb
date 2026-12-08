module Varydn
  module Audit
    # Who approved a merged pull request, and whether it still counted when
    # it merged, read the way GitHub reads reviews: each reviewer's latest
    # approving, change-requesting or dismissing review is their decision,
    # and a comment changes nothing.
    #
    # An approver is a bot (an automated account), self (the pull request's
    # author, or the author of one of its commits, approving their own
    # work) or human. An approval of a commit other than the one that
    # merged predates the last commit: whatever was pushed after it was not
    # reviewed.
    class PullRequestApprovals
      DECISIONS = %w[APPROVED CHANGES_REQUESTED DISMISSED].freeze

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
        approvals.any? { |approval| approval.approver_class == "human" }
      end

      def current_human?
        approvals.any? { |approval| approval.approver_class == "human" && approval.current }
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
        return "self" if contributors.include?(review.reviewer)

        "human"
      end

      def contributors
        @contributors ||= ([ @pull.author ] + @pull.commits.flat_map { |commit| [ commit.author ] }).compact.uniq
      end

      def last_commit
        @pull.head_sha || @pull.commits.last&.sha
      end
    end
  end
end
