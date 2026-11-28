RSpec.describe Varydn::Audit::Assessment do
  let(:times) { [ Time.utc(2026, 11, 25, 12, 0, 0), Time.utc(2026, 11, 25, 12, 0, 2) ] }
  let(:clock) { -> { times.shift } }

  it "collects findings from every check into a report" do
    Dir.mktmpdir("acme-health") do |repository|
      checks = [
        ->(_repository) { [ build_finding(severity: "low", rule_id: "test.low") ] },
        ->(_repository) { [] },
        ->(_repository) { [ build_finding(severity: "high", rule_id: "test.high") ] }
      ]

      report = described_class.new(repository, checks:, clock:).run

      expect(report.findings.map(&:rule_id)).to eq(%w[test.high test.low])
      expect(report.root_name).to eq(File.basename(repository))
      expect([ report.started_at,
               report.finished_at ]).to eq([ Time.utc(2026, 11, 25, 12, 0, 0), Time.utc(2026, 11, 25, 12, 0, 2) ])
    end
  end

  it "hands every check the same repository and reports its file counts" do
    Dir.mktmpdir do |repository|
      File.write(File.join(repository, "CLAUDE.md"), "rules")
      File.binwrite(File.join(repository, "logo.png"), "\x89PNG\0\0")
      received = []
      check = lambda do |checked|
        received << checked
        []
      end

      report = described_class.new(repository, checks: [ check, check ]).run

      expect(received.uniq.size).to eq(1)
      expect(received.first.root).to eq(Pathname(repository).expand_path)
      expect([ report.files_scanned, report.files_skipped, report.skipped["binary"] ]).to eq([ 1, 1, 1 ])
    end
  end

  it "does not run any check against a missing root" do
    check = ->(_repository) { raise "check ran" }

    expect { described_class.new("/nonexistent/varydn-audit", checks: [ check ]).run }
      .to raise_error(Varydn::Audit::Error, "/nonexistent/varydn-audit does not exist")
  end
end
