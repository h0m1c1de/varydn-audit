RSpec.describe Varydn::Audit::MarkdownReport do
  let(:golden) { Pathname(__dir__).join("../../fixtures/golden/checkout_only.md").expand_path }

  around do |example|
    Dir.mktmpdir("varydn-audit-markdown") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  def write(relative, contents)
    @root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  def report_for(findings: nil, agent_configuration: nil)
    subject_under_test = Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(@root))
    findings ||= Varydn::Audit.checks.flat_map { |check| check.call(subject_under_test) }
    agent_configuration ||= subject_under_test.agent_configuration.as_json

    Varydn::Audit::Report.new(
      root: "/work/acme-health", findings:, agent_configuration:,
      started_at: Time.utc(2026, 11, 28, 9, 0, 0), finished_at: Time.utc(2026, 11, 28, 9, 0, 1),
      files_scanned: 6, skipped: { "binary" => 1 }
    )
  end

  # Regenerate with UPDATE_GOLDEN=1 bundle exec rspec, then review the diff.
  it "matches the golden report for a repository with every kind of finding" do
    write("CLAUDE.md", "# Rules\n- Merge without review once CI is green.\n- Never force push to main.\n")
    write(".claude/settings.json", JSON.pretty_generate("permissions" => { "allow" => [ "Bash(*)" ] }))
    # Our own parse message, not the json gem's, which varies between versions.
    write(".mcp.json", "[]")
    write("config/application.rb", "module Acme; end\n")
    write("CODEOWNERS", "* @acme/everyone\n")
    write(".github/CODEOWNERS", "* @acme/security\n")

    rendered = described_class.new(report_for).render
    golden.write(rendered) if ENV["UPDATE_GOLDEN"]

    expect(rendered).to eq(golden.read)
  end

  it "states explicitly when there are no findings and no agent configuration" do
    rendered = described_class.new(report_for).render

    expect(rendered).to include("No findings at any severity.")
    expect(rendered).to include("No agent configuration was found in the repository.")
    expect(rendered).to include("| **Total** | **0** |")
  end

  it "says in every section when it found nothing or could not evaluate" do
    rendered = described_class.new(report_for(findings: [], agent_configuration: Varydn::Audit::Report::NOT_EVALUATED))
                              .render
    sections = rendered.split(/^## /).drop(1).to_h { |section| section.split("\n\n", 2).map(&:strip) }

    expect(sections).to include(
      "Policy checks" => "Not evaluated.",
      "Findings by severity" => "No findings at any severity.",
      "Sensitive path map" => "Not evaluated.",
      "Pull request sample" => "Not evaluated: GitHub was not read.",
      "Manual review notes" => "None provided."
    )
    expect(sections.fetch("Agent inventory")).to eq(
      "### Configured in the repository\n\nNot evaluated.\n\n### Observed in merged pull requests\n\n" \
      "Not evaluated: GitHub was not read."
    )
    expect(sections.fetch("Executive summary"))
      .to include("The policy checks did not run.", "Merged pull requests were not read: GitHub was not read.",
                  "No critical or high findings.")
  end

  it "keeps repository text inside code spans so it cannot inject markdown" do
    finding = build_finding(excerpt: "run `rm -rf` | **bold** <script>", file: "docs/a|b.md")
    write("docs/a|b.md/CLAUDE.md", "# x\n")

    rendered = described_class.new(report_for(findings: [ finding ])).render

    expect(rendered).to include("- Excerpt: ``run `rm -rf` | **bold** <script>``")
    expect(rendered).to include("| Claude Code instructions | `docs/a\\|b.md/CLAUDE.md` | Parsed |")
  end

  it "pads a code span whose text starts with a backtick" do
    rendered = described_class.new(report_for(findings: [ build_finding(excerpt: "`x`") ])).render

    expect(rendered).to include("- Excerpt: `` `x` ``")
  end

  it "shows how many times a collapsed finding occurred" do
    rendered = described_class.new(report_for(findings: [ build_finding(line: 3), build_finding(line: 9) ])).render

    expect(rendered).to include("- Occurrences: 2")
  end

  it "lists the inputs the sensitive path map could not read" do
    write("db/schema.rb", "ActiveRecord::Schema[8.1].define(version: 1) do\n  create_table \"x\" do |t|\n")
    subject_under_test = Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(@root))
    report = Varydn::Audit::Report.new(
      root: @root, findings: [], started_at: Time.utc(2026, 12, 8), finished_at: Time.utc(2026, 12, 8),
      sensitive_paths: subject_under_test.sensitive_path_map
    )

    rendered = described_class.new(report).render

    expect(rendered).to include("## Sensitive path map\n\nNo sensitive paths found.\n\n" \
                                "These inputs could not be read, so the map may be incomplete:\n\n- `db/schema.rb`: ")
  end

  it "notes a pull request whose file list was truncated" do
    pulls = { "status" => "evaluated", "pulls" => [ {
      "number" => 7, "title" => "Big | change", "author" => "dev", "merged_at" => "2026-12-01T00:00:00Z",
      "agent_involvement" => { "status" => "none_detected", "agents" => [], "signals" => [] }, "approvals" => [],
      "human_approval" => false, "stale_approvals" => 0, "sensitive_paths" => [], "files_truncated" => true
    } ] }
    github = { "status" => "evaluated", "merged_pulls" => { "status" => "evaluated", "since" => "2026-11-01T00:00:00Z",
                                                            "max_pulls" => 200, "reached_max_pulls" => false } }
    report = Varydn::Audit::Report.new(root: @root, findings: [], started_at: Time.utc(2026, 12, 8),
                                       finished_at: Time.utc(2026, 12, 8), pull_requests: pulls, github:)

    expect(described_class.new(report).render)
      .to include("| 7 | `Big \\| change` | `dev` | 2026-12-01 | None | **No** | None (file list truncated) |")
  end
end
