RSpec.describe Varydn::Audit::ReportView do
  def pull(number, signals: [], agents: [], human_approval: true, sensitive: [], truncated: false)
    {
      "number" => number, "title" => "PR #{number}", "author" => "dev", "merged_at" => "2026-12-0#{number}T10:00:00Z",
      "agent_involvement" => { "status" => signals.empty? ? "none_detected" : "detected", "agents" => agents,
                               "signals" => signals },
      "approvals" => [], "human_approval" => human_approval, "stale_approvals" => 0,
      "sensitive_paths" => sensitive.map { |category| { "path" => "x.rb", "glob" => "x.rb", "category" => category } },
      "files_truncated" => truncated
    }
  end

  def signal(strength, agent)
    { "signal" => strength == "strong" ? "bot_actor" : "co_author_trailer", "strength" => strength, "agent" => agent,
      "evidence" => "evidence" }
  end

  def view_of(pulls, findings: [])
    report = Varydn::Audit::Report.new(
      root: "/work/acme", findings:, started_at: Time.utc(2026, 12, 8), finished_at: Time.utc(2026, 12, 8),
      pull_requests: { "status" => "evaluated", "pulls" => pulls }
    )
    described_class.new(report)
  end

  let(:view) do
    view_of([
              pull(1, signals: [ signal("weak", "claude_code") ], agents: [ "claude_code" ], human_approval: false,
                      sensitive: %w[payments auth payments]),
              pull(2, signals: [ signal("strong", "claude_code") ], agents: [ "claude_code" ]),
              pull(3, signals: [ signal("strong", nil) ], human_approval: false, truncated: true),
              pull(4)
            ])
  end

  it "names the agents in each pull request with its strongest signal" do
    rows = view.pull_rows.map { |row| [ row.number, row.agents, row.strength ] }

    expect(rows).to eq([ [ 1, [ "Claude Code" ], "weak" ], [ 2, [ "Claude Code" ], "strong" ],
                         [ 3, [ "Unidentified automation" ], "strong" ], [ 4, [], nil ] ])
  end

  it "counts each agent's pull requests and whether any signal was strong" do
    expect(view.observed_agents.map(&:to_h)).to eq([
                                                     { name: "Claude Code", pulls: 2, strong: true },
                                                     { name: "Unidentified automation", pulls: 1, strong: true }
                                                   ])
  end

  it "marks a pull request that merged a sensitive change without a human approval" do
    expect(view.pull_rows.map(&:unreviewed_sensitive?)).to eq([ true, false, false, false ])
    expect(view.pull_rows.first.sensitive_categories).to eq(%w[auth payments])
  end

  it "lists the worst findings once per title, counting each" do
    findings = [ build_finding(severity: "critical", title: "Bad", file: "a.rb"),
                 build_finding(severity: "critical", title: "Bad", file: "b.rb"),
                 build_finding(severity: "high", title: "Worse later", file: "c.rb"),
                 build_finding(severity: "medium", title: "Minor", file: "d.rb") ]

    expect(view_of([], findings:).top_risks.map(&:to_h)).to eq([
                                                                 { title: "Bad", severity: "critical", count: 2 },
                                                                 { title: "Worse later", severity: "high", count: 1 }
                                                               ])
  end

  it "falls back to the id of an agent the vocabulary does not name" do
    expect(view.agent_name("someone_new")).to eq("someone_new")
  end

  describe "#finding_scope" do
    def unowned(count, listed)
      files = Array.new(listed) { |index| "app/models/model_#{index}.rb" }
      build_finding(rule_id: "governance.sensitive_path_unowned",
                    evidence: { "unowned_count" => count, "unowned_files" => files })
    end

    it "gives how many files a finding stands for" do
      expect(view.finding_scope(unowned(3, 3))).to eq("Files in this category without a code owner: 3.")
    end

    it "says when report.json lists only some of them" do
      expect(view.finding_scope(unowned(179, 20)))
        .to eq("Files in this category without a code owner: 179. report.json lists the first 20.")
    end

    it "has nothing to say about a finding at one location" do
      expect(view.finding_scope(build_finding)).to be_nil
    end
  end
end
