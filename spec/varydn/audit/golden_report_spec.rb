require "fileutils"

# The whole report, both formats, for a fixture checkout assessed against
# recorded GitHub answers. Regenerate with UPDATE_GOLDEN=1 bundle exec rspec,
# then read the diff as a reviewer would read the report.
RSpec.describe "The golden assessment report" do
  let(:fixtures) { Pathname(__dir__).join("../../fixtures").expand_path }
  let(:golden) { fixtures.join("golden") }

  around do |example|
    Dir.mktmpdir("varydn-audit-golden") do |directory|
      @root = Pathname(directory).join("acme-clinic")
      FileUtils.cp_r(fixtures.join("repositories/acme-clinic"), @root)
      example.run
    end
  end

  def assess(fixture, notes: nil)
    collection, client = fixture_collection(fixture)
    clock = [ Time.utc(2026, 12, 8, 15, 0, 0), Time.utc(2026, 12, 8, 15, 0, 4) ].each
    Varydn::Audit::Assessment.new(@root, checks: Varydn::Audit.checks, github: collection, notes:,
                                         clock: -> { clock.next }).run
  ensure
    client&.close
  end

  def matches_golden(name, rendered)
    path = golden.join(name)
    path.write(rendered) if ENV["UPDATE_GOLDEN"]

    expect(rendered).to eq(path.read(encoding: Encoding::UTF_8))
  end

  let(:report) { assess("merged_pulls_paginated", notes: fixtures.join("review_notes.md").read) }

  it "renders report.md" do
    matches_golden("assessment.md", Varydn::Audit::MarkdownReport.new(report).render)
  end

  it "renders report.html" do
    matches_golden("assessment.html", Varydn::Audit::HtmlReport.new(report).render)
  end

  it "renders report.json" do
    matches_golden("assessment.json", report.to_json)
  end

  it "writes a report.json the schema accepts" do
    require "json_schemer"
    schema = JSONSchemer.schema(Pathname(__dir__).join("../../../data/report.schema.json").expand_path)

    expect(schema.validate(report.as_json).map { |error| error["error"] }).to be_empty
  end

  it "renders every section, in order" do
    headings = Varydn::Audit::MarkdownReport.new(report).render.scan(/^## (.+)$/).flatten

    expect(headings).to eq([
                             "Executive summary", "Policy checks", "Findings by severity", "Sensitive path map",
                             "Agent inventory", "Pull request sample", "Control mapping",
                             "Methodology and limitations", "Manual review notes"
                           ])
  end

  # The sample report published on varydn.com, from an invented history in
  # which agents wrote two of the five merged pull requests. Copy sample.html
  # to the website as sample-report.html after regenerating it.
  context "with the sample history" do
    let(:report) { assess("sample_clinic", notes: fixtures.join("review_notes.md").read) }

    it "renders report.md" do
      matches_golden("sample.md", Varydn::Audit::MarkdownReport.new(report).render)
    end

    it "renders report.html" do
      matches_golden("sample.html", Varydn::Audit::HtmlReport.new(report).render)
    end

    it "flags the agent's unreviewed change to the patient model" do
      critical = report.findings.select { |finding| finding.severity == "critical" }

      expect(critical.map(&:file)).to eq([ "github:pulls/318" ])
      expect(critical.first.excerpt).to include("Claude Code", "app/models/patient.rb")
    end
  end
end
