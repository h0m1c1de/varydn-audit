module Varydn
  module Audit
    # What the merged pull requests show about review: per pull request, the
    # agent involvement signals, who approved it and how, and which
    # sensitive paths it touched. Evaluated only when the history was read.
    class PullRequestReview
      MATCH_FLAGS = File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH

      Touch = Data.define(:path, :glob, :category) do
        def as_json
          to_h.transform_keys(&:to_s)
        end
      end

      def initialize(github, sensitive_paths:, agent_signals: AgentSignals.default)
        @github = github
        @sensitive_paths = sensitive_paths
        @agent_signals = agent_signals
      end

      def involvement(pull)
        @agent_signals.involvement(pull)
      end

      def approvals(pull)
        PullRequestApprovals.new(pull, agent_signals: @agent_signals)
      end

      # Sensitive globs the pull request's files match, by File.fnmatch, the
      # renamed-from path included: moving a sensitive file is a change to it.
      # A lockfile counts only when its diff changes a security gem.
      def sensitive_touches(pull)
        changes(pull).product(@sensitive_paths.entries).filter_map do |(path, file), entry|
          next unless File.fnmatch(entry.glob, path, MATCH_FLAGS) && entry.sensitive_change?(file)

          Touch.new(path:, glob: entry.glob, category: entry.category)
        end.uniq
      end

      def changes(pull)
        pull.files.flat_map { |file| [ file.path, file.previous_path ].compact.map { |path| [ path, file ] } }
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
        approvals = approvals(pull)
        {
          "number" => pull.number, "title" => pull.title, "author" => pull.author, "merged_at" => pull.merged_at,
          "agent_involvement" => involvement(pull), "approvals" => approvals.approvals.map(&:as_json),
          "human_approval" => approvals.human?, "stale_approvals" => approvals.stale.size,
          "sensitive_paths" => sensitive_touches(pull).map(&:as_json), "files_truncated" => pull.files_truncated?
        }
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
