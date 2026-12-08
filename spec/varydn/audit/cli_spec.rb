RSpec.describe Varydn::Audit::CLI do
  subject(:status) { described_class.new(argv, stdout:, stderr:, checks:).call }

  let(:stdout) { StringIO.new }
  let(:stderr) { StringIO.new }
  let(:checks) { [] }

  around do |example|
    Dir.mktmpdir("varydn-audit-cli") do |directory|
      @repository = directory
      example.run
    end
  end

  attr_reader :repository

  def check_returning(*severities)
    lambda do |_subject|
      severities.map.with_index { |severity, index| build_finding(severity:, rule_id: "test.#{severity}_#{index}") }
    end
  end

  def recording_check(received)
    lambda do |checked|
      received << checked.repository.root
      []
    end
  end

  describe "--version" do
    let(:argv) { [ "--version" ] }

    it "prints the version and exits cleanly" do
      expect(status).to eq(described_class::EXIT_CLEAN)
      expect(stdout.string).to eq("varydn-audit #{Varydn::Audit::VERSION}\n")
    end
  end

  describe "--help" do
    let(:argv) { [ "--help" ] }

    it "prints usage to stdout and exits cleanly" do
      expect(status).to eq(described_class::EXIT_CLEAN)
      expect(stdout.string).to include("Usage: varydn-audit assess PATH")
    end
  end

  describe "with no arguments" do
    let(:argv) { [] }

    it "prints usage to stderr and exits with a usage error" do
      expect(status).to eq(described_class::EXIT_ERROR)
      expect(stderr.string).to include("Usage: varydn-audit assess PATH")
      expect(stdout.string).to be_empty
    end
  end

  describe "an unknown command" do
    let(:argv) { [ "scan" ] }

    it "names the command and exits with a usage error" do
      expect(status).to eq(described_class::EXIT_ERROR)
      expect(stderr.string).to eq("varydn-audit: unknown command scan. Run varydn-audit --help\n")
    end
  end

  describe "an unknown global flag" do
    let(:argv) { [ "--token", "secret" ] }

    it "rejects it without echoing a backtrace" do
      expect(status).to eq(described_class::EXIT_ERROR)
      expect(stderr.string).to eq("varydn-audit: invalid option: --token\n")
    end
  end

  describe "assess" do
    context "with a directory and no findings" do
      let(:argv) { [ "assess", repository ] }

      it "reports the count and exits cleanly" do
        expect(status).to eq(described_class::EXIT_CLEAN)
        expect(stdout.string).to eq("0 findings in #{Pathname(repository).expand_path}\n")
      end
    end

    context "with a relative path" do
      let(:argv) { [ "assess", "." ] }

      it "expands it against the working directory" do
        expected_root = Dir.chdir(repository) do
          status
          Dir.pwd
        end

        expect(stdout.string).to eq("0 findings in #{expected_root}\n")
      end
    end

    context "with --help" do
      let(:argv) { [ "assess", "--help" ] }

      it "prints assess options and exits cleanly" do
        expect(status).to eq(described_class::EXIT_CLEAN)
        expect(stdout.string).to include("--fail-on LEVEL")
      end
    end

    context "with a missing path" do
      let(:argv) { [ "assess", File.join(repository, "absent") ] }

      it "exits with a one line error" do
        expect(status).to eq(described_class::EXIT_ERROR)
        expect(stderr.string.lines.size).to eq(1)
        expect(stderr.string).to include("absent does not exist")
      end
    end

    context "with a file instead of a directory" do
      let(:argv) { [ "assess", File.join(repository, "Gemfile") ] }

      before { File.write(File.join(repository, "Gemfile"), "") }

      it "exits with a one line error" do
        expect(status).to eq(described_class::EXIT_ERROR)
        expect(stderr.string).to include("Gemfile is not a directory")
      end
    end

    context "without a path" do
      let(:argv) { [ "assess" ] }

      it "exits with a usage error" do
        expect(status).to eq(described_class::EXIT_ERROR)
        expect(stderr.string).to eq("varydn-audit: assess takes exactly one PATH, got 0\n")
      end
    end

    context "with two paths" do
      let(:argv) { [ "assess", repository, repository ] }

      it "exits with a usage error" do
        expect(status).to eq(described_class::EXIT_ERROR)
        expect(stderr.string).to include("got 2")
      end
    end

    context "with an unknown severity for --fail-on" do
      let(:argv) { [ "assess", repository, "--fail-on", "severe" ] }

      it "exits with a usage error" do
        expect(status).to eq(described_class::EXIT_ERROR)
        expect(stderr.string).to include("invalid argument: --fail-on severe")
      end
    end

    context "with findings below the default threshold" do
      let(:argv) { [ "assess", repository ] }
      let(:checks) { [ check_returning("medium", "low") ] }

      it "exits cleanly and pluralizes the count" do
        expect(status).to eq(described_class::EXIT_CLEAN)
        expect(stdout.string).to start_with("2 findings in ")
      end
    end

    context "with a finding at the default threshold" do
      let(:argv) { [ "assess", repository ] }
      let(:checks) { [ check_returning("high") ] }

      it "exits with the findings status" do
        expect(status).to eq(described_class::EXIT_FINDINGS)
        expect(stdout.string).to start_with("1 finding in ")
      end
    end

    context "with --fail-on lowered below the findings" do
      let(:argv) { [ "assess", repository, "--fail-on", "low" ] }
      let(:checks) { [ check_returning("low"), check_returning("low") ] }

      it "exits with the findings status" do
        expect(status).to eq(described_class::EXIT_FINDINGS)
      end
    end

    context "with --fail-on raised above the findings" do
      let(:argv) { [ "assess", repository, "--fail-on", "critical" ] }
      let(:checks) { [ check_returning("high") ] }

      it "exits cleanly" do
        expect(status).to eq(described_class::EXIT_CLEAN)
      end
    end

    it "passes the expanded root to every check" do
      received = []
      checks = [ recording_check(received), recording_check(received) ]

      described_class.new([ "assess", repository ], stdout:, stderr:, checks:).call

      expect(received).to eq([ Pathname(repository).expand_path ] * 2)
    end
  end

  describe "assess --notes" do
    let(:output) { File.join(repository, "out") }
    let(:notes) { File.join(repository, "notes.md") }
    let(:argv) { [ "assess", repository, "--no-github", "--output", output, "--notes", notes ] }

    it "carries the operator's notes into both reports" do
      File.write(notes, "Reviewed with the CTO.\n")

      expect(status).to eq(described_class::EXIT_CLEAN)
      expect(JSON.parse(File.read(File.join(output, "report.json")))["notes"]).to eq("Reviewed with the CTO.\n")
      expect(File.read(File.join(output, "report.md")))
        .to end_with("## Manual review notes\n\nReviewed with the CTO.\n")
    end

    it "refuses a notes file it cannot read before assessing anything" do
      expect(status).to eq(described_class::EXIT_ERROR)
      expect(stderr.string).to start_with("varydn-audit: --notes #{notes} could not be read: ")
      expect(File.exist?(output)).to be(false)
    end

    it "refuses a notes file larger than the limit" do
      File.write(notes, "x" * (described_class::Notes::LIMIT + 1))

      expect(status).to eq(described_class::EXIT_ERROR)
      expect(stderr.string).to eq("varydn-audit: --notes #{notes} is larger than 64 KB\n")
    end

    it "refuses a notes file that is not UTF-8" do
      File.binwrite(notes, "caf\xE9\n")

      expect(status).to eq(described_class::EXIT_ERROR)
      expect(stderr.string).to eq("varydn-audit: --notes #{notes} is not UTF-8 text\n")
    end
  end

  describe "assess --output" do
    let(:output) { File.join(repository, "out", "nested") }
    let(:argv) { [ "assess", repository, "--output", output ] }
    let(:checks) { [ check_returning("medium") ] }

    it "writes report.json into a created directory and names it" do
      expect(status).to eq(described_class::EXIT_CLEAN)

      report = JSON.parse(File.read(File.join(output, "report.json")))
      expect(report["findings"].size).to eq(1)
      expect(stdout.string).to include("Wrote #{Pathname(output).expand_path.join("report.json")}")
    end

    it "exits with a one line error when the directory cannot be created" do
      argv << "--no-github"
      File.write(File.join(repository, "out"), "")

      expect(status).to eq(described_class::EXIT_ERROR)
      expect(stderr.string).to start_with("varydn-audit: could not write the report to ")
      expect(stderr.string.lines.size).to eq(1)
    end
  end

  describe "assess with the default checks" do
    subject(:status) { described_class.new(argv, stdout:, stderr:).call }

    let(:output) { File.join(repository, "out") }

    before do
      File.write(File.join(repository, "CLAUDE.md"), "# Rules\n")
      File.write(File.join(repository, ".mcp.json"), "{")
    end

    context "when the threshold is above the findings" do
      let(:argv) { [ "assess", repository, "--output", output ] }

      it "inventories agent configuration and reports the unparseable file" do
        expect(status).to eq(described_class::EXIT_CLEAN)

        report = JSON.parse(File.read(File.join(output, "report.json")))
        expect(report["agent_configuration"]["files"].map { |file| file["path"] }).to eq([ ".mcp.json", "CLAUDE.md" ])
        expect(report["findings"].map { |finding| finding["rule_id"] })
          .to eq(%w[agent.secret_path_not_denied config.unparseable])
      end
    end

    context "when the threshold meets the findings" do
      let(:argv) { [ "assess", repository, "--fail-on", "medium" ] }

      it "exits with the findings status" do
        expect(status).to eq(described_class::EXIT_FINDINGS)
      end
    end
  end

  describe "an interrupt" do
    let(:argv) { [ "assess", repository ] }
    let(:checks) { [ ->(_root) { raise Interrupt } ] }

    it "exits with the conventional interrupted status" do
      expect(status).to eq(described_class::EXIT_INTERRUPTED)
    end
  end
end
