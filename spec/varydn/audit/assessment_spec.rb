RSpec.describe Varydn::Audit::Assessment do
  let(:finding) { Data.define(:severity) }

  it "collects findings from every check in order" do
    Dir.mktmpdir do |repository|
      checks = [
        ->(_root) { [ finding.new(severity: "low") ] },
        ->(_root) { [] },
        ->(_root) { [ finding.new(severity: "high"), finding.new(severity: "info") ] }
      ]

      result = described_class.new(repository, checks:).run

      expect(result.findings.map(&:severity)).to eq(%w[low high info])
      expect(result.root).to eq(Pathname(repository).expand_path)
    end
  end

  it "does not run any check against a missing root" do
    check = ->(_root) { raise "check ran" }

    expect { described_class.new("/nonexistent/varydn-audit", checks: [ check ]).run }
      .to raise_error(Varydn::Audit::Error, "/nonexistent/varydn-audit does not exist")
  end

  describe Varydn::Audit::Assessment::Result do
    it "fails only when a finding meets the threshold" do
      result = described_class.new(root: Pathname("/"), findings: [ finding.new(severity: "medium") ])

      expect(result.fails?("medium")).to be(true)
      expect(result.fails?("high")).to be(false)
    end

    it "never fails without findings" do
      expect(described_class.new(root: Pathname("/"), findings: []).fails?("info")).to be(false)
    end
  end
end
