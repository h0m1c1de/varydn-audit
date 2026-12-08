require "json_schemer"

RSpec.describe Varydn::Audit::Report do
  let(:started_at) { Time.utc(2026, 11, 25, 12, 0, 0) }
  let(:finished_at) { Time.utc(2026, 11, 25, 12, 0, 4) }
  let(:schema) { JSONSchemer.schema(Pathname(__dir__).join("../../../data/report.schema.json").expand_path) }

  def report_for(findings, root: "/Users/someone/code/acme-health", **timing)
    described_class.new(root:, findings:, started_at:, finished_at:, **timing)
  end

  let(:findings) do
    [
      build_finding(severity: "low", file: "b.md", rule_id: "agent.low_thing"),
      build_finding(severity: "critical", file: "z.json", rule_id: "secret.in_config", category: "secrets"),
      build_finding(severity: "high", file: "a.md", line: 9),
      build_finding(severity: "high", file: "a.md", line: 2, excerpt: "other"),
      build_finding(severity: "medium", file: "github:branches/main", line: nil, category: "branch_protection")
    ]
  end

  it "validates against the committed schema" do
    errors = schema.validate(JSON.parse(report_for(findings).to_json)).map { |error| error["error"] }

    expect(errors).to be_empty
  end

  it "validates with an agent configuration inventory, parsed and unparsed" do
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, "CLAUDE.md"), "# Rules\n")
      File.write(File.join(directory, ".mcp.json"), "{")
      configuration = Varydn::Audit::AgentConfiguration.new(Varydn::Audit::Repository.new(directory))
      report = report_for(configuration.findings, agent_configuration: configuration.as_json)

      expect(schema.validate(JSON.parse(report.to_json)).map { |error| error["error"] }).to be_empty
    end
  end

  it "marks the agent configuration not evaluated when none was given" do
    expect(JSON.parse(report_for([]).to_json)["agent_configuration"])
      .to eq("status" => "not_evaluated", "files" => [])
  end

  it "validates with no findings" do
    expect(schema.valid?(JSON.parse(report_for([]).to_json))).to be(true)
  end

  it "orders findings worst first, then by file and line" do
    ordered = report_for(findings).findings.map { |finding| [ finding.severity, finding.file, finding.line ] }

    expect(ordered).to eq([
                            [ "critical", "z.json", 3 ],
                            [ "high", "a.md", 2 ],
                            [ "high", "a.md", 9 ],
                            [ "medium", "github:branches/main", nil ],
                            [ "low", "b.md", 3 ]
                          ])
  end

  it "produces identical JSON for the same findings in any input order" do
    first = report_for(findings).to_json
    second = report_for(findings.reverse).to_json
    third = report_for(findings.shuffle(random: Random.new(7))).to_json

    expect(second).to eq(first)
    expect(third).to eq(first)
  end

  it "differs between runs only in the scan timestamps" do
    later = described_class.new(root: "/elsewhere/acme-health", findings:,
                                started_at: started_at + 3600, finished_at: finished_at + 3600)

    strip_timing = lambda do |report|
      JSON.parse(report.to_json).tap { |json| json["scan"].delete("started_at") && json["scan"].delete("finished_at") }
    end

    expect(strip_timing.call(later)).to eq(strip_timing.call(report_for(findings)))
  end

  it "collapses findings that share a fingerprint into the first location" do
    duplicates = [ build_finding(line: 40), build_finding(line: 4), build_finding(line: 12, occurrences: 2) ]

    collapsed = report_for(duplicates).findings

    expect(collapsed.size).to eq(1)
    expect(collapsed.first.line).to eq(4)
    expect(collapsed.first.occurrences).to eq(4)
  end

  it "summarizes by severity and category from the collapsed findings" do
    summary = report_for(findings + [ build_finding(severity: "low", file: "b.md",
                                                    rule_id: "agent.low_thing") ]).summary

    expect(summary).to eq(
      "low" => 1, "medium" => 1, "high" => 2, "critical" => 1, "total" => 5,
      "by_category" => { "agent_configuration" => 3, "branch_protection" => 1, "secrets" => 1 }
    )
  end

  it "records only the root directory name" do
    scan = JSON.parse(report_for([]).to_json)["scan"]

    expect(scan["root"]).to eq("acme-health")
    expect(report_for([]).to_json).not_to include("/Users/someone")
  end

  it "writes UTC ISO 8601 timestamps and the counts it was given" do
    local_start = Time.new(2026, 11, 25, 7, 0, 0, "-05:00")
    report = described_class.new(root: "/r", findings: [], started_at: local_start, finished_at: local_start + 1,
                                 files_scanned: 12, skipped: { "binary" => 2, "ignored" => 1 })

    expect(JSON.parse(report.to_json)["scan"]).to eq(
      "root" => "r", "started_at" => "2026-11-25T12:00:00Z", "finished_at" => "2026-11-25T12:00:01Z",
      "files_scanned" => 12, "files_skipped" => 3,
      "skipped" => {
        "ignored" => 1, "untracked" => 0, "excluded_directory" => 0, "outside_root" => 0,
        "not_a_file" => 0, "binary" => 2, "oversized" => 0, "unreadable" => 0
      }
    )
  end

  it "refuses a skip reason the walker does not produce" do
    expect { report_for([], skipped: { "misc" => 1 }) }.to raise_error(ArgumentError, "unknown skip reasons: misc")
  end

  it "refuses a finish before the start" do
    expect { described_class.new(root: "/r", findings: [], started_at: finished_at, finished_at: started_at) }
      .to raise_error(ArgumentError, "finished_at is before started_at")
  end

  describe "#fails?" do
    it "fails only when a finding meets the threshold" do
      report = report_for([ build_finding(severity: "medium") ])

      expect(report.fails?("medium")).to be(true)
      expect(report.fails?("high")).to be(false)
    end

    it "never fails without findings" do
      expect(report_for([]).fails?("low")).to be(false)
    end
  end

  # The acceptance gate for T2: no secret handed to a finding may reach the
  # serialized report, in the excerpt, the fingerprint or anywhere else.
  describe "secret containment" do
    secrets = {
      "aws access key" => "AKIAIOSFODNN7EXAMPLE",
      "github token" => "ghp_R8zQm2Lx9vTn4Kp7Wd1Yc6Hb3Js5Fg0Ae2Iu",
      "stripe live key" => "sk_live_51HxQm2Lx9vTn4Kp7Wd1Yc6Hb",
      "short password" => "hunter2pw",
      "private key body" => "MIIEvQIBADANBgkqhkiG9w0BAQEFAASC"
    }

    let(:report_json) do
      seeded = secrets.values.each_with_index.map do |secret, index|
        build_finding(
          rule_id: "secret.case_#{index}", file: "config/agent_#{index}.json", category: "secrets",
          excerpt: %(  "env": { "VALUE": "#{secret}", "AGAIN": "#{secret}" }), secrets: [ secret ]
        )
      end
      report_for(seeded).to_json
    end

    secrets.each do |description, secret|
      it "never serializes the #{description}" do
        expect(report_json).not_to include(secret)
        expect(report_json).not_to include(secret[4..])
        expect(report_json).not_to include(Digest::SHA256.hexdigest(secret))
      end
    end
  end
end
