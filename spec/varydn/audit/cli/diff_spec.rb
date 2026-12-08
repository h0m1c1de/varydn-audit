RSpec.describe "varydn-audit diff" do
  subject(:status) { Varydn::Audit::CLI.new([ "diff", *arguments ], stdout:, stderr:, checks: []).call }

  let(:stdout) { StringIO.new }
  let(:stderr) { StringIO.new }

  def fixture(name)
    File.expand_path("../../../fixtures/diff/#{name}.json", __dir__)
  end

  context "with two reports of one repository" do
    let(:arguments) { [ fixture("before"), fixture("after") ] }

    it "prints new, resolved and persisting findings and exits cleanly" do
      expect(status).to eq(Varydn::Audit::CLI::EXIT_CLEAN)
      expect(stdout.string).to eq(<<~TEXT)
        #{fixture("before")} (2026-09-01T15:00:00Z) to #{fixture("after")} (2026-12-01T15:00:00Z)
        1 new, 1 resolved, 2 persisting

        New:
          medium   agent.local_settings_committed  .claude/settings.local.json  Personal Claude Code settings are committed

        Resolved:
          critical secret.aws_access_key_id  config/deploy.yml:12  AWS access key ID

        Persisting:
          high     agent.unrestricted_shell  .claude/settings.json:7  Claude Code may run any shell command without asking
          high     agent.review_bypass.merge_without_review  CLAUDE.md:4  Agent instructions permit merging without review
      TEXT
      expect(stderr.string).to be_empty
    end
  end

  context "with --json" do
    let(:arguments) { [ "--json", fixture("before"), fixture("after") ] }

    it "prints the comparison as JSON" do
      expect(status).to eq(Varydn::Audit::CLI::EXIT_CLEAN)
      expect(JSON.parse(stdout.string)["summary"]).to eq("new" => 1, "resolved" => 1, "persisting" => 2)
    end
  end

  context "with --fail-on" do
    it "exits 1 when a new finding is at or above the level" do
      expect(Varydn::Audit::CLI.new([ "diff", "--fail-on", "medium", fixture("before"), fixture("after") ],
                                    stdout:, stderr:).call).to eq(Varydn::Audit::CLI::EXIT_FINDINGS)
    end

    it "ignores persisting findings above the level" do
      expect(Varydn::Audit::CLI.new([ "diff", "--fail-on", "high", fixture("before"), fixture("after") ],
                                    stdout:, stderr:).call).to eq(Varydn::Audit::CLI::EXIT_CLEAN)
    end
  end

  context "when nothing changed" do
    let(:arguments) { [ fixture("after"), fixture("after") ] }

    it "says none under new and resolved" do
      status
      expect(stdout.string).to include("0 new, 0 resolved, 3 persisting", "New:\n  none", "Resolved:\n  none")
    end
  end

  context "with reports from another schema version" do
    let(:arguments) { [ fixture("before"), fixture("schema_version_2") ] }

    it "exits 2 with an error that says what to do" do
      expect(status).to eq(Varydn::Audit::CLI::EXIT_ERROR)
      expect(stderr.string).to start_with("varydn-audit: #{fixture("schema_version_2")} has schema_version 2, ")
      expect(stderr.string).to end_with("compares schema_version 1 only. Assess both with the same version.\n")
      expect(stdout.string).to be_empty
    end
  end

  context "with reports of different repositories" do
    let(:arguments) { [ fixture("before"), other ] }
    let(:other) do
      path = File.join(Dir.mktmpdir("varydn-audit-diff"), "other.json")
      document = JSON.parse(File.read(fixture("after")))
      File.write(path, JSON.generate(document.merge("scan" => document["scan"].merge("root" => "other-app"))))
      path
    end

    after { FileUtils.rm_rf(File.dirname(other)) }

    it "compares them but warns" do
      expect(status).to eq(Varydn::Audit::CLI::EXIT_CLEAN)
      expect(stderr.string).to include("warning: the reports assess different repositories (acme-clinic and other-app)")
    end
  end

  context "with the wrong number of paths" do
    let(:arguments) { [ fixture("before") ] }

    it "exits 2" do
      expect(status).to eq(Varydn::Audit::CLI::EXIT_ERROR)
      expect(stderr.string).to include("diff takes OLD.json and NEW.json, got 1 paths")
    end
  end

  context "with --help" do
    let(:arguments) { [ "--help" ] }

    it "prints the diff options" do
      expect(status).to eq(Varydn::Audit::CLI::EXIT_CLEAN)
      expect(stdout.string).to include("Usage: varydn-audit diff OLD.json NEW.json", "--fail-on LEVEL", "--json")
    end
  end
end
