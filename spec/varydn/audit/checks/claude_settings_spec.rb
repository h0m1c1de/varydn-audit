RSpec.describe Varydn::Audit::Checks::ClaudeSettings do
  around do |example|
    Dir.mktmpdir("varydn-audit-settings") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  attr_reader :root

  def write(relative, contents)
    root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  def settings(path = ".claude/settings.json", allow: [], deny: [], mode: nil)
    permissions = { "allow" => allow, "deny" => deny }
    permissions["defaultMode"] = mode if mode
    write(path, JSON.pretty_generate("permissions" => permissions))
  end

  def findings
    described_class.call(Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(root)))
  end

  def rule_ids
    findings.map(&:rule_id)
  end

  def undenied
    findings.select { |finding| finding.rule_id == "agent.secret_path_not_denied" }
            .map { |finding| finding.evidence["secret_path"] }
  end

  let(:all_denied) { [ "Read(./.env)", "Read(./.env.*)" ] }

  describe "agent.unrestricted_shell" do
    [ "Bash", "Bash(*)", "Bash(*:*)", "Bash( * )" ].each do |rule|
      it "fires on #{rule.inspect}, locating the rule's line" do
        settings(allow: [ "Read", rule ], deny: all_denied)

        finding = findings.find { |candidate| candidate.rule_id == "agent.unrestricted_shell" }

        expect(finding).to have_attributes(severity: "high", file: ".claude/settings.json", line: 5, excerpt: rule)
      end
    end

    it "does not fire on scoped Bash rules" do
      settings(allow: [ "Bash(bin/rails test:*)", "Bash(git status)", "Bashful" ], deny: all_denied)

      expect(rule_ids).to be_empty
    end

    it "fires in committed local settings and nested settings too" do
      settings(".claude/settings.local.json", allow: [ "Bash(*)" ])
      settings("engines/billing/.claude/settings.json", allow: [ "Bash" ])

      expect(findings.select { |finding| finding.rule_id == "agent.unrestricted_shell" }.map(&:file))
        .to eq([ ".claude/settings.local.json", "engines/billing/.claude/settings.json" ])
    end

    it "skips settings that did not parse" do
      write(".claude/settings.json", %({"permissions": {"allow": ["Bash(*)"]}))

      expect(rule_ids).not_to include("agent.unrestricted_shell")
    end
  end

  describe "agent.permissions_bypassed" do
    it "fires on bypassPermissions" do
      write(".claude/settings.json", <<~JSON)
        {
          "permissions": {
            "defaultMode": "bypassPermissions",
            "deny": #{JSON.generate(all_denied)}
          }
        }
      JSON

      expect(findings.map { |finding| [ finding.rule_id, finding.line ] })
        .to eq([ [ "agent.permissions_bypassed", 3 ] ])
    end

    it "does not fire on other modes" do
      settings(mode: "acceptEdits", deny: all_denied)

      expect(rule_ids).to be_empty
    end
  end

  describe "agent.secret_path_not_denied" do
    it "fires for .env files when Claude settings exist without a deny" do
      settings

      expect(undenied).to eq([ "env_files" ])
      expect(findings.first).to have_attributes(file: ".claude/settings.json", line: nil, severity: "medium")
    end

    it "fires when the project only has CLAUDE.md, pointing at where the fix goes" do
      write("CLAUDE.md", "# Rules\n")

      expect(findings.map { |finding| [ finding.file, finding.evidence["secret_path"] ] })
        .to eq([ [ ".claude/settings.json", "env_files" ] ])
    end

    it "does not fire in a repository that does not use Claude Code" do
      write("AGENTS.md", "# Rules\n")
      write(".cursorrules", "rules\n")

      expect(findings).to be_empty
    end

    it "adds the Rails key paths in a Rails application" do
      write("config/application.rb", "module Acme; end\n")
      settings

      expect(undenied).to eq(%w[env_files rails_master_key rails_credentials_keys])
    end

    it "keeps one finding per secret path through the report's fingerprint collapse" do
      write("config/application.rb", "module Acme; end\n")
      settings

      report = Varydn::Audit::Report.new(root:, findings:, started_at: Time.now, finished_at: Time.now)

      expect(report.findings.map { |finding| finding.evidence["secret_path"] })
        .to contain_exactly("env_files", "rails_master_key", "rails_credentials_keys")
      expect(report.findings.map(&:excerpt)).to include("missing deny: Read(./.env), Read(./.env.*)")
    end

    it "suppresses only the path a deny rule covers" do
      write("config/application.rb", "module Acme; end\n")
      settings(deny: [ "Read(./config/master.key)" ])

      expect(undenied).to eq(%w[env_files rails_credentials_keys])
    end

    it "is satisfied by the rules it suggests" do
      write("config/application.rb", "module Acme; end\n")
      settings(deny: described_class::SECRET_PATHS.flat_map(&:suggested))

      expect(undenied).to be_empty
    end

    it "counts denies in the local settings at the root" do
      settings
      settings(".claude/settings.local.json", deny: [ "Read(**/.env*)" ])

      expect(undenied).to be_empty
    end

    it "does not count denies in nested settings, which do not govern the root" do
      write("CLAUDE.md", "# Rules\n")
      settings("engines/billing/.claude/settings.json", deny: [ "Read" ])

      expect(undenied).to eq([ "env_files" ])
    end

    {
      "Read" => true, "Read(**)" => true, "Read(.env*)" => true, "Read(**/.env*)" => true,
      "Read(/.env*)" => true, "Read(./.env)" => false, "Edit(.env*)" => false,
      "Read(//Users/me/app/.env*)" => false, "Read(~/.env*)" => false, "Read(config/.env*)" => false,
      "not a rule (" => false
    }.each do |rule, covers|
      it "#{covers ? "treats" : "does not treat"} #{rule.inspect} as covering every .env file" do
        settings(deny: [ rule ])

        expect(undenied.include?("env_files")).to be(!covers)
      end
    end
  end

  it "runs as part of the default checks" do
    expect(Varydn::Audit.checks).to include(described_class)
  end
end
