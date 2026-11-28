RSpec.describe Varydn::Audit::MarkdownReport do
  let(:golden) { Pathname(__dir__).join("../../fixtures/report.md").expand_path }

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

  it "marks every section it cannot evaluate yet" do
    rendered = described_class.new(report_for(findings: [], agent_configuration: Varydn::Audit::Report::NOT_EVALUATED))
                              .render

    expect(rendered.scan(/^## (.+)$/).flatten).to eq([
                                                       "Summary", "Findings", "Agent configuration inventory",
                                                       "Sensitive path map", "Pull request sample", "Control mapping",
                                                       "Methodology and limitations"
                                                     ])
    expect(rendered.scan("Not evaluated").size).to eq(4)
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
end
