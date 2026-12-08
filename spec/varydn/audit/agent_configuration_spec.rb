require "open3"

RSpec.describe Varydn::Audit::AgentConfiguration do
  around do |example|
    Dir.mktmpdir("varydn-audit-agents") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  attr_reader :root

  def write(relative, contents)
    root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  def inventory
    described_class.new(Varydn::Audit::Repository.new(root))
  end

  def entry(path)
    inventory.entries.find { |candidate| candidate.path == path }
  end

  describe "detection, one fixture per file type" do
    it "summarizes CLAUDE.md at any depth, ignoring fenced code" do
      write("engines/billing/CLAUDE.md", <<~MARKDOWN)
        # Billing engine
        See @docs/billing.md and @AGENTS.md. Ping @oncall or ops@acme.test.
        ```bash
        # not a heading @not/an-import.md
        ```
        ## Rules
      MARKDOWN

      expect(entry("engines/billing/CLAUDE.md")).to have_attributes(
        kind: "claude_instructions",
        summary: { "lines" => 6, "headings" => [ "Billing engine", "Rules" ],
                   "imports" => [ "docs/billing.md", "AGENTS.md" ] }
      )
    end

    it "summarizes AGENTS.md" do
      write("AGENTS.md", "# Agents\n")

      expect(entry("AGENTS.md").kind).to eq("agents_instructions")
    end

    it "summarizes Claude settings with hook commands but no env values" do
      write(".claude/settings.json", JSON.generate(
                                       "permissions" => { "allow" => [ "Bash(*)", 7 ], "deny" => [ "Read(.env)" ],
                                                          "defaultMode" => "acceptEdits" },
                                       "hooks" => {
                                         "PreToolUse" => [ { "matcher" => "Bash",
                                                             "hooks" => [ { "type" => "command",
                                                                            "command" => "bin/guard" } ] } ],
                                         "Notification" => [ { "hooks" => [ { "command" => "say done" }, "odd" ] } ],
                                         "Stop" => "not a list"
                                       },
                                       "env" => { "STRIPE_KEY" => "sk_live_51HxQm2Lx9vTn4Kp7Wd1Yc6Hb" },
                                       "enableAllProjectMcpServers" => true
                                     ))

      summary = entry(".claude/settings.json").summary

      expect(summary).to eq(
        "permissions" => { "allow" => [ "Bash(*)" ], "deny" => [ "Read(.env)" ], "ask" => [],
                           "default_mode" => "acceptEdits", "additional_directories" => [] },
        "hooks" => [
          { "event" => "Notification", "matcher" => nil, "type" => nil, "command" => "say done" },
          { "event" => "PreToolUse", "matcher" => "Bash", "type" => "command", "command" => "bin/guard" }
        ],
        "env_keys" => [ "STRIPE_KEY" ], "enabled_mcp_servers" => [], "enable_all_project_mcp_servers" => true
      )
      expect(JSON.generate(inventory.as_json)).not_to include("sk_live")
    end

    it "summarizes committed local settings as their own kind" do
      write(".claude/settings.local.json", "{}")

      expect(entry(".claude/settings.local.json").kind).to eq("claude_local_settings")
    end

    it "summarizes MCP servers by executable and endpoint, never arguments or credentials" do
      write(".mcp.json", JSON.generate("mcpServers" => {
                                         "sentry" => {
                                           "type" => "http", "url" => "https://bot:pw@mcp.sentry.test/v1/mcp?token=abc#frag"
                                         },
                                         "db" => { "command" => "npx -y server-postgres",
                                                   "args" => [ "--password", "hunter2pw" ] },
                                         "legacy" => { "url" => "http://legacy.test:8080/sse" },
                                         "broken" => { "url" => "http://exa mple" },
                                         "pathless" => { "url" => "mailto:ops@acme.test" },
                                         "odd" => "not an object"
                                       }))

      servers = entry(".mcp.json").summary["servers"].map do |server|
        server.values_at("name", "transport", "command", "url")
      end

      expect(servers).to eq([
                              [ "broken", "http", nil, nil ],
                              [ "db", "stdio", "npx", nil ],
                              [ "legacy", "http", nil, "http://legacy.test:8080/sse" ],
                              [ "odd", "unknown", nil, nil ],
                              [ "pathless", "http", nil, nil ],
                              [ "sentry", "http", nil, "https://mcp.sentry.test/v1/mcp" ]
                            ])
      expect(JSON.generate(inventory.as_json)).not_to include("hunter2pw", "token=abc", "bot:pw", "frag")
    end

    it "parses Cursor rule front matter, including unquoted globs YAML would reject" do
      write(".cursor/rules/models/phi.mdc", <<~MDC)
        ---
        description: Handling patient data
        globs: app/models/*.rb, *.rake
        alwaysApply: false
        ---
        Never log PHI.
      MDC

      expect(entry(".cursor/rules/models/phi.mdc")).to have_attributes(
        kind: "cursor_rule",
        summary: { "description" => "Handling patient data", "globs" => [ "app/models/*.rb", "*.rake" ],
                   "always_apply" => false, "lines" => 6 }
      )
    end

    it "summarizes a legacy .cursorrules file" do
      write(".cursorrules", "Use RSpec.\n")

      expect(entry(".cursorrules").kind).to eq("cursor_legacy_rules")
    end

    it "summarizes Copilot repository instructions" do
      write(".github/copilot-instructions.md", "# Copilot\n")

      expect(entry(".github/copilot-instructions.md").kind).to eq("copilot_instructions")
    end

    it "parses Copilot path instructions and their applyTo list" do
      write(".github/instructions/ruby.instructions.md", <<~MARKDOWN)
        ---
        applyTo:
          - "app/**/*.rb"
          - 'lib/**/*.rb'
        ---
        Prefer service objects.
      MARKDOWN

      expect(entry(".github/instructions/ruby.instructions.md").summary)
        .to eq("apply_to" => [ "app/**/*.rb", "lib/**/*.rb" ], "lines" => 6)
    end

    it "summarizes an approvals policy by its top level keys" do
      write(".claude/approvals.yml", "version: 1\npolicies:\n  - name: sensitive\n")

      expect(entry(".claude/approvals.yml")).to have_attributes(kind: "claude_approvals",
                                                                summary: { "keys" => %w[policies version] })
    end

    it "reads CODEOWNERS in all three locations and marks the one GitHub uses" do
      write("CODEOWNERS", "* @acme/everyone\n")
      write("docs/CODEOWNERS", "* @acme/docs\n")
      write(".github/CODEOWNERS", <<~CODEOWNERS)
        # Security owns the sensitive paths
        app/models/patient.rb @acme/security @alice # PHI
        docs/\\#notes.md @acme/docs
        /vendor/
      CODEOWNERS

      effective = inventory.of_kind("codeowners").to_h { |owners| [ owners.path, owners.summary["effective"] ] }

      expect(effective).to eq(".github/CODEOWNERS" => true, "CODEOWNERS" => false, "docs/CODEOWNERS" => false)
      expect(entry(".github/CODEOWNERS").summary["rules"]).to eq([
                                                                   { "pattern" => "app/models/patient.rb",
                                                                     "owners" => [ "@acme/security", "@alice" ],
                                                                     "line" => 2 },
                                                                   { "pattern" => "docs/\\#notes.md",
                                                                     "owners" => [ "@acme/docs" ], "line" => 3 },
                                                                   { "pattern" => "/vendor/", "owners" => [],
                                                                     "line" => 4 }
                                                                 ])
    end

    it "falls back to root CODEOWNERS when there is none under .github" do
      write("CODEOWNERS", "* @acme/everyone\n")
      write("docs/CODEOWNERS", "* @acme/docs\n")

      expect(entry("CODEOWNERS").summary["effective"]).to be(true)
      expect(entry("docs/CODEOWNERS").summary["effective"]).to be(false)
    end

    it "ignores files that only resemble agent configuration" do
      write("docs/claude.md", "lowercase\n")
      write("app/CODEOWNERS", "* @nobody\n")
      write(".claude/commands/deploy.md", "# Deploy\n")
      write("lib/settings.json", "{}")

      expect(inventory.entries).to be_empty
    end
  end

  describe "unparseable files" do
    describe "the line of a JSON error" do
      let(:text) { %({\n  "a": 1,\n  "b": 2 "c"\n}) }

      def line_of(message) = Varydn::Audit::AgentConfiguration::Documents.json_error_line(message, text)

      it "takes the parser's line when its token is there" do
        expect(line_of(%(expected ',' or '}' after object value, got: '"c"' at line 3 column 10))).to eq(3)
      end

      it "corrects a parser that names the line before" do
        expect(line_of(%(expected ',' or '}' after object value, got: '"c"' at line 2 column 10))).to eq(3)
      end

      it "names no line it cannot confirm" do
        expect(line_of(%(expected ',' or '}' after object value, got: '"q"' at line 2 column 10))).to be_nil
        expect(line_of(%(unexpected token at '{\n  "a": 1'))).to be_nil
      end
    end

    it "reports malformed JSON as a finding without echoing its contents, and keeps going" do
      write(".claude/settings.json", %({\n  "env": { "TOKEN": "ghp_R8zQm2Lx9vTn4Kp7Wd1Yc6Hb3Js5Fg0Ae2Iu" "x" }\n}))
      write("CLAUDE.md", "# Still read\n")

      configuration = inventory
      finding = configuration.findings.find { |candidate| candidate.rule_id == "config.unparseable" }

      line = 2 if Gem::Version.new(JSON::VERSION) >= Gem::Version.new("2.10")
      expect(finding).to have_attributes(file: ".claude/settings.json", line:, severity: "medium")
      expect(configuration.entries.map(&:path)).to eq([ ".claude/settings.json", "CLAUDE.md" ])
      expect(JSON.generate([ configuration.as_json, finding.as_json ])).not_to include("ghp_")
    end

    it "reports a JSON document that is not an object" do
      write(".mcp.json", "[]")

      expect(entry(".mcp.json").error).to eq("expected a JSON object at the top level")
    end

    it "reports mcpServers that is not an object" do
      write(".mcp.json", %({"mcpServers": []}))

      expect(entry(".mcp.json").error).to eq("mcpServers must be an object")
    end

    it "reports malformed YAML at the line where the broken construct opens" do
      write(".claude/approvals.yml", "version: 1\npolicies: [unclosed\n")

      expect(entry(".claude/approvals.yml")).to have_attributes(parsed?: false, error_line: 2)
    end

    it "rejects YAML aliases and non mapping documents" do
      write(".claude/approvals.yml", "base: &base\n  a: 1\nother: *base\n")

      expect(entry(".claude/approvals.yml").parsed?).to be(false)

      write(".claude/approvals.yml", "- just\n- a list\n")
      expect(entry(".claude/approvals.yml").error).to eq("expected a mapping at the top level")
    end

    it "accepts an empty approvals file" do
      write(".claude/approvals.yml", "")

      expect(entry(".claude/approvals.yml").summary).to eq("keys" => [])
    end

    it "reports front matter that never closes" do
      write(".cursor/rules/broken.mdc", "---\ndescription: x\n")

      expect(entry(".cursor/rules/broken.mdc")).to have_attributes(
        error: "front matter opened on line 1 is never closed", error_line: 1
      )
    end

    it "reports a front matter line that is not key: value" do
      write(".github/instructions/a.instructions.md", "---\napplyTo: app/**\nthis is prose\n---\n")

      expect(entry(".github/instructions/a.instructions.md")).to have_attributes(
        error: "expected `key: value`", error_line: 3
      )
    end

    it "survives invalid UTF-8 and a byte order mark" do
      write("CLAUDE.md", "# Caf\xE9\n".b)
      write(".mcp.json", "﻿{}")

      expect([ entry("CLAUDE.md").parsed?, entry(".mcp.json").parsed? ]).to eq([ true, true ])
    end
  end

  describe "the inventory" do
    it "says explicitly when no agent configuration exists" do
      write("README.md", "# App\n")

      expect(inventory.as_json).to eq("status" => "none_found", "files" => [])
      expect(inventory).not_to be_found
    end

    it "lists entries in path order with their parse state" do
      write(".mcp.json", "{")
      write("AGENTS.md", "# A\n")

      expect(inventory.as_json["files"].map { |file| file.values_at("path", "parsed") })
        .to eq([ [ ".mcp.json", false ], [ "AGENTS.md", true ] ])
    end
  end

  describe "committed local settings" do
    def git(*arguments)
      _output, error, status = Open3.capture3("git", "-C", root.to_s, *arguments)
      raise "git failed: #{error}" unless status.success?
    end

    it "is a finding when the file is tracked" do
      git("init", "-q")
      write(".claude/settings.local.json", "{}")
      git("add", "--force", ".claude/settings.local.json")

      expect(inventory.findings.map { |finding| [ finding.rule_id, finding.file ] })
        .to eq([ [ "agent.local_settings_committed", ".claude/settings.local.json" ] ])
    end

    it "is not a finding when the file is gitignored" do
      git("init", "-q")
      write(".gitignore", ".claude/settings.local.json\n")
      write(".claude/settings.local.json", "{}")
      git("add", ".gitignore")

      expect(inventory.findings).to be_empty
    end

    it "is not a finding outside git, where nothing is committed" do
      write(".claude/settings.local.json", "{}")

      expect(inventory.findings).to be_empty
    end
  end

  describe ".scrub" do
    it "blanks every quoted span and keeps only the first line" do
      expect(described_class.scrub(%(unexpected 'ghp_abc' near "sk_live" and `x`\nsecond line)))
        .to eq("unexpected '...' near '...' and '...'")
    end
  end
end
