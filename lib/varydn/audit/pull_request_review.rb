module Varydn
  module Audit
    # What the merged pull requests show about review: per pull request, the
    # agent involvement signals. Evaluated only when the history was read.
    class PullRequestReview
      def initialize(github, agent_signals: AgentSignals.default)
        @github = github
        @agent_signals = agent_signals
      end

      def evaluated?
        history["status"] == "evaluated"
      end

      def pulls
        @github.merged_pulls
      end

      def as_json
        return { "status" => "not_evaluated", "reason" => history.fetch("reason") } unless evaluated?

        { "status" => "evaluated", "pulls" => pulls.map { |pull| pull_json(pull) } }
      end

      private

      def pull_json(pull)
        { "number" => pull.number, "title" => pull.title, "author" => pull.author, "merged_at" => pull.merged_at,
          "agent_involvement" => @agent_signals.involvement(pull) }
      end

      def history
        @history ||= begin
          github = @github.as_json
          github["merged_pulls"] || { "status" => "not_evaluated",
                                      "reason" => github["reason"] || "GitHub was not read" }
        end
      end
    end
  end
end
