RSpec.describe Varydn::Audit::Assessment do
  let(:times) { [ Time.utc(2026, 11, 25, 12, 0, 0), Time.utc(2026, 11, 25, 12, 0, 2) ] }
  let(:clock) { -> { times.shift } }

  it "collects findings from every check into a report" do
    Dir.mktmpdir("acme-health") do |repository|
      checks = [
        ->(_root) { [ build_finding(severity: "low", rule_id: "test.low") ] },
        ->(_root) { [] },
        ->(_root) { [ build_finding(severity: "high", rule_id: "test.high") ] }
      ]

      report = described_class.new(repository, checks:, clock:).run

      expect(report.findings.map(&:rule_id)).to eq(%w[test.high test.low])
      expect(report.root_name).to eq(File.basename(repository))
      expect([ report.started_at,
               report.finished_at ]).to eq([ Time.utc(2026, 11, 25, 12, 0, 0), Time.utc(2026, 11, 25, 12, 0, 2) ])
    end
  end

  it "passes the expanded root to every check" do
    Dir.mktmpdir do |repository|
      received = []
      check = lambda do |root|
        received << root
        []
      end

      described_class.new(repository, checks: [ check, check ]).run

      expect(received).to eq([ Pathname(repository).expand_path ] * 2)
    end
  end

  it "does not run any check against a missing root" do
    check = ->(_root) { raise "check ran" }

    expect { described_class.new("/nonexistent/varydn-audit", checks: [ check ]).run }
      .to raise_error(Varydn::Audit::Error, "/nonexistent/varydn-audit does not exist")
  end
end
