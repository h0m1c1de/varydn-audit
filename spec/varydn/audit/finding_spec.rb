RSpec.describe Varydn::Audit::Finding do
  it "redacts the excerpt on construction" do
    finding = build_finding(excerpt: %(  "token": "ghp_abcdefghijklmnopqrstuvwxyz0123456789"),
                            secrets: [ "ghp_abcdefghijklmnopqrstuvwxyz0123456789" ])

    expect(finding.excerpt).to eq(%("token": "ghp_****************"))
  end

  it "keeps the excerpt redacted and the fingerprint stable through #with" do
    finding = build_finding(excerpt: "key=abcdefghijklmnop", secrets: [ "abcdefghijklmnop" ])

    copy = finding.with(occurrences: 3)

    expect(copy.excerpt).to eq(finding.excerpt)
    expect(copy.fingerprint).to eq(finding.fingerprint)
    expect(copy.occurrences).to eq(3)
  end

  it "excludes the line number from the fingerprint" do
    expect(build_finding(line: 3).fingerprint).to eq(build_finding(line: 90).fingerprint)
  end

  it "includes the rule, file and excerpt in the fingerprint" do
    original = build_finding.fingerprint

    expect(build_finding(rule_id: "agent.other").fingerprint).not_to eq(original)
    expect(build_finding(file: "AGENTS.md").fingerprint).not_to eq(original)
    expect(build_finding(excerpt: "allow less").fingerprint).not_to eq(original)
  end

  it "accepts findings that have no line" do
    finding = build_finding(file: "github:branches/main", line: nil)

    expect(finding.as_json).to include("file" => "github:branches/main", "line" => nil)
  end

  it "normalizes symbol severities to strings" do
    expect(build_finding(severity: :high).severity).to eq("high")
  end

  it "deep freezes evidence with string keys" do
    finding = build_finding(evidence: { permissions: [ "Bash(*)" ], source: { path: "x" } })

    expect(finding.evidence).to eq("permissions" => [ "Bash(*)" ], "source" => { "path" => "x" })
    expect(finding.evidence).to be_frozen
    expect(finding.evidence["permissions"]).to be_frozen
    expect(finding.evidence["source"]["path"]).to be_frozen
  end

  it "does not freeze the caller's evidence" do
    evidence = { "permissions" => [ "Bash(*)" ] }
    build_finding(evidence:)

    expect(evidence).not_to be_frozen
    expect(evidence["permissions"]).not_to be_frozen
  end

  describe "validation" do
    {
      "an unknown severity" => [ { severity: "info" }, "unknown severity: \"info\"" ],
      "an uppercase rule id" => [ { rule_id: "Agent.Config" }, "must be lowercase words" ],
      "a rule id with spaces" => [ { rule_id: "agent config" }, "must be lowercase words" ],
      "a blank title" => [ { title: "  " }, "title is blank" ],
      "a blank category" => [ { category: "" }, "category is blank" ],
      "an over long title" => [ { title: "t" * 201 }, "title is longer than 200 characters" ],
      "a non string remediation" => [ { remediation: nil }, "remediation must be a string" ],
      "an absolute file" => [ { file: "/Users/someone/app/CLAUDE.md" }, "must be relative to the repository" ],
      "a home relative file" => [ { file: "~/CLAUDE.md" }, "must be relative to the repository" ],
      "a file leaving the repository" => [ { file: "app/../../etc/passwd" }, "must not leave the repository" ],
      "a zero line" => [ { line: 0 }, "line must be nil or a positive integer" ],
      "a string line" => [ { line: "3" }, "line must be nil or a positive integer" ],
      "zero occurrences" => [ { occurrences: 0 }, "occurrences must be a positive integer" ],
      "a non boolean test flag" => [ { in_test_code: "yes" }, "in_test_code must be true or false" ]
    }.each do |description, (overrides, message)|
      it "rejects #{description}" do
        expect { build_finding(**overrides) }.to raise_error(ArgumentError, /#{Regexp.escape(message)}/)
      end
    end

    it "allows a blank excerpt and remediation" do
      expect(build_finding(excerpt: "", remediation: "")).to be_a(described_class)
    end
  end
end
