RSpec.describe Varydn::Audit::ReportDiff do
  subject(:diff) { described_class.read(fixture("before"), fixture("after")) }

  def fixture(name)
    File.expand_path("../../fixtures/diff/#{name}.json", __dir__)
  end

  def rule_ids(findings)
    findings.map { |finding| finding["rule_id"] }
  end

  around do |example|
    Dir.mktmpdir("varydn-audit-diff") do |directory|
      @directory = directory
      example.run
    end
  end

  def write(name, contents)
    File.join(@directory, name).tap { |path| File.write(path, contents) }
  end

  def report_with(**changes)
    write("changed.json", JSON.generate(JSON.parse(File.read(fixture("after"))).merge(changes)))
  end

  it "lists findings only in the newer report as new" do
    expect(rule_ids(diff.added)).to eq([ "agent.local_settings_committed" ])
  end

  it "lists findings only in the older report as resolved" do
    expect(rule_ids(diff.resolved)).to eq([ "secret.aws_access_key_id" ])
  end

  it "keeps a finding whose line moved as persisting, at its new location" do
    expect(rule_ids(diff.persisting)).to eq([ "agent.unrestricted_shell", "agent.review_bypass.merge_without_review" ])
    expect(diff.persisting.first["line"]).to eq(7)
  end

  it "orders each bucket worst first" do
    persisting = described_class.read(fixture("after"), fixture("after")).persisting
    expect(persisting.map { |finding| finding["severity"] }).to eq(%w[high high medium])
  end

  it "summarizes the comparison as JSON" do
    expect(diff.as_json).to include(
      "schema_version" => 1,
      "reports" => {
        "old" => { "root" => "acme-clinic", "started_at" => "2026-09-01T15:00:00Z", "findings" => 3 },
        "new" => { "root" => "acme-clinic", "started_at" => "2026-12-01T15:00:00Z", "findings" => 3 }
      },
      "summary" => { "new" => 1, "resolved" => 1, "persisting" => 2 }
    )
    expect(diff.as_json.fetch("new").first.fetch("fingerprint")).to eq(diff.added.first["fingerprint"])
  end

  it "knows whether both reports assess the same repository" do
    expect(diff).to be_same_repository
    other = report_with("scan" => { "root" => "other-app", "started_at" => "2026-12-01T15:00:00Z" })
    expect(described_class.read(fixture("before"), other)).not_to be_same_repository
  end

  it "refuses a report from another schema version, naming the file and both versions" do
    expect { described_class.read(fixture("before"), fixture("schema_version_2")) }
      .to raise_error(Varydn::Audit::Error) { |error|
        expect(error.message).to include("schema_version_2.json has schema_version 2, but this varydn-audit",
                                         "compares schema_version 1 only")
      }
  end

  it "refuses a file that is not JSON" do
    expect { described_class.read(fixture("before"), write("report.md", "# Report")) }
      .to raise_error(Varydn::Audit::Error, /report\.md is not JSON/)
  end

  it "refuses JSON that is not a varydn-audit report" do
    scan = write("scan.json", JSON.generate("tool" => { "name" => "varydn-cipher" }, "schema_version" => 1))
    expect { described_class.read(scan, fixture("after")) }
      .to raise_error(Varydn::Audit::Error, /scan\.json is not a varydn-audit report\.json/)
    expect { described_class.read(write("list.json", "[]"), fixture("after")) }
      .to raise_error(Varydn::Audit::Error, /list\.json is not a varydn-audit report\.json/)
  end

  it "refuses findings it cannot match" do
    expect { described_class.read(fixture("before"), report_with("findings" => [ { "severity" => "high" } ])) }
      .to raise_error(Varydn::Audit::Error, /changed\.json has malformed findings/)
  end

  it "refuses a file it cannot read" do
    expect { described_class.read(fixture("before"), File.join(@directory, "missing.json")) }
      .to raise_error(Varydn::Audit::Error, /missing\.json could not be read/)
  end
end
