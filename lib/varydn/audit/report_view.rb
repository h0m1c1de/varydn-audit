module Varydn
  module Audit
    # What report.md and report.html both show, derived once from a Report's
    # own data: the summary figures, the policy checks, the pull request sample
    # and the agents seen in it. The renderers only lay it out, so the two
    # formats cannot disagree.
    class ReportView
      TOP_RISKS = 5
      RISK_LEVELS = %w[critical high].freeze

      Risk = Data.define(:title, :severity, :count)
      ObservedAgent = Data.define(:name, :pulls, :strong)
      PullRow = Data.define(:number, :title, :author, :merged_on, :agents, :strength, :human_approval,
                            :sensitive_categories, :files_truncated) do
        def unreviewed_sensitive? = !human_approval && sensitive_categories.any?
      end

      include Prose

      attr_reader :report

      def initialize(report, agent_signals: AgentSignals.default)
        @report = report
        @agent_signals = agent_signals
      end

      def severity_counts
        report.summary.slice(*Severity::LEVELS)
      end

      # The worst findings by title, worst first, for the executive summary.
      def top_risks
        risky = report.findings.select { |finding| RISK_LEVELS.include?(finding.severity) }
        risky.group_by { |finding| [ finding.severity, finding.title ] }.map do |(severity, title), group|
          Risk.new(title:, severity:, count: group.size)
        end.first(TOP_RISKS)
      end

      def checks
        report.checks
      end

      def check_tally
        Governance::STATUSES.to_h { |status| [ status, checks.count { |check| check["status"] == status } ] }
      end

      def pulls_evaluated?
        report.pull_requests["status"] == "evaluated"
      end

      def pulls_reason
        report.pull_requests["reason"]
      end

      # The merged pull request window as it was read, or nil when it was not.
      def window
        history = report.github["merged_pulls"]
        history if history && history["status"] == "evaluated"
      end

      def pull_rows
        return [] unless pulls_evaluated?

        @pull_rows ||= report.pull_requests.fetch("pulls").map { |pull| pull_row(pull) }
      end

      def pull_tally
        {
          read: pull_rows.size, agent_involved: pull_rows.count { |row| row.agents.any? },
          without_human_approval: pull_rows.count { |row| !row.human_approval },
          unreviewed_sensitive: pull_rows.count(&:unreviewed_sensitive?)
        }
      end

      def observed_agents
        names = pull_rows.flat_map(&:agents).uniq.sort
        names.map do |name|
          rows = pull_rows.select { |row| row.agents.include?(name) }
          ObservedAgent.new(name:, pulls: rows.size, strong: rows.any? { |row| row.strength == "strong" })
        end
      end

      def sensitive_paths
        report.sensitive_paths
      end

      # Controls grouped under their framework's name, in mapping order.
      def controls_by_framework(mapping: ControlMapping.default)
        names = mapping.controls.values.to_h { |control| [ control.framework, control.framework_name ] }
        report.controls.group_by { |control| names.fetch(control["framework"]) }
      end

      def category_label(category)
        SensitivePaths::Rules.default.categories.fetch(category, category)
      end

      def agent_name(agent_id)
        @agent_signals.name_of(agent_id) || agent_id
      end

      private

      def pull_row(pull)
        involvement = pull.fetch("agent_involvement")
        signals = involvement.fetch("signals")

        PullRow.new(
          number: pull.fetch("number"), title: pull.fetch("title"), author: pull.fetch("author"),
          merged_on: pull.fetch("merged_at")[0, 10], agents: agent_names(involvement, signals),
          strength: strength(signals), human_approval: pull.fetch("human_approval"),
          sensitive_categories: sensitive_categories(pull), files_truncated: pull.fetch("files_truncated")
        )
      end

      # A bot actor that matches no known agent is still involvement, named
      # by its signal rather than dropped.
      def agent_names(involvement, signals)
        named = involvement.fetch("agents").map { |agent| agent_name(agent) }
        unnamed = signals.any? { |signal| signal["agent"].nil? } ? [ "Unidentified automation" ] : []
        (named + unnamed).uniq
      end

      def sensitive_categories(pull)
        pull.fetch("sensitive_paths").map { |touch| touch["category"] }.uniq.sort
      end

      def strength(signals)
        return if signals.empty?

        signals.any? { |signal| signal["strength"] == "strong" } ? "strong" : "weak"
      end
    end
  end
end
