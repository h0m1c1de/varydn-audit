module Varydn
  module Audit
    # Every file in the repository that instructs, permits or constrains an AI
    # coding agent, each with a parsed summary. A file that does not parse is
    # still inventoried and becomes a finding, and the run carries on.
    class AgentConfiguration
      class ParseError < StandardError
        attr_reader :line

        def initialize(message, line: nil)
          super(message)
          @line = line
        end
      end

      MATCH_FLAGS = File::FNM_PATHNAME | File::FNM_DOTMATCH

      # GitHub reads the first CODEOWNERS it finds, in this order.
      CODEOWNERS_PRECEDENCE = %w[.github/CODEOWNERS CODEOWNERS docs/CODEOWNERS].freeze

      KINDS = {
        "claude_instructions" => [ [ "**/CLAUDE.md" ], :markdown ],
        "agents_instructions" => [ [ "**/AGENTS.md" ], :markdown ],
        "claude_settings" => [ [ "**/.claude/settings.json" ], :claude_settings ],
        "claude_local_settings" => [ [ "**/.claude/settings.local.json" ], :claude_settings ],
        "mcp_config" => [ [ "**/.mcp.json" ], :mcp_config ],
        "cursor_rule" => [ [ "**/.cursor/rules/**/*.mdc" ], :cursor_rule ],
        "cursor_legacy_rules" => [ [ "**/.cursorrules" ], :markdown ],
        "copilot_instructions" => [ [ ".github/copilot-instructions.md" ], :markdown ],
        "copilot_path_instructions" => [ [ ".github/instructions/**/*.instructions.md" ], :copilot_path_instructions ],
        "claude_approvals" => [ [ ".claude/approvals.yml" ], :approvals ],
        "codeowners" => [ CODEOWNERS_PRECEDENCE, :codeowners ]
      }.freeze

      Entry = Data.define(:kind, :path, :summary, :error, :error_line) do
        def parsed?
          error.nil?
        end

        def as_json
          { "kind" => kind, "path" => path, "parsed" => parsed?, "summary" => summary, "error" => error }
        end
      end

      def self.kind_of(path)
        KINDS.find { |_kind, (patterns, _summarizer)| patterns.any? { |glob| File.fnmatch(glob, path, MATCH_FLAGS) } }
             &.first
      end

      # JSON and YAML parser messages quote the text they choked on, which in a
      # config file may be a token. Quoted spans are blanked before such a
      # message is kept. Messages this tool writes itself are not scrubbed.
      def self.scrub(message)
        message.lines.first.to_s.gsub(/'[^']*'|"[^"]*"|`[^`]*`/, "'...'").strip
      end

      attr_reader :entries

      def initialize(repository)
        @repository = repository
        @entries = mark_effective_codeowners(build_entries).freeze
      end

      def found?
        entries.any?
      end

      def of_kind(kind)
        entries.select { |entry| entry.kind == kind }
      end

      def findings
        entries.reject(&:parsed?).map { |entry| unparseable(entry) } + committed_local_settings
      end

      def as_json
        { "status" => found? ? "found" : "none_found", "files" => entries.map(&:as_json) }
      end

      private

      def build_entries
        @repository.files.filter_map do |file|
          kind = self.class.kind_of(file.path)
          entry(kind, file) if kind
        end
      end

      def entry(kind, file)
        summary = Summaries.public_send(KINDS.fetch(kind).last, file.read.scrub)
        Entry.new(kind:, path: file.path, summary:, error: nil, error_line: nil)
      rescue ParseError => error
        Entry.new(kind:, path: file.path, summary: nil, error: error.message, error_line: error.line)
      end

      def mark_effective_codeowners(entries)
        effective = CODEOWNERS_PRECEDENCE.find { |path| entries.any? { |entry| entry.path == path } }

        entries.map do |entry|
          next entry unless entry.kind == "codeowners"

          entry.with(summary: entry.summary.merge("effective" => entry.path == effective))
        end
      end

      def unparseable(entry)
        Finding.new(
          rule_id: "config.unparseable", category: "agent_configuration", severity: "medium",
          title: "Agent configuration file could not be parsed", file: entry.path, line: entry.error_line,
          excerpt: "", evidence: { "kind" => entry.kind, "error" => entry.error },
          remediation: "Fix the syntax. A tool that cannot parse this file may ignore every rule in it, " \
                       "and this assessment could not evaluate it."
        )
      end

      # Only meaningful in git: in a plain directory nothing is committed.
      def committed_local_settings
        return [] unless @repository.git?

        of_kind("claude_local_settings").map do |entry|
          Finding.new(
            rule_id: "agent.local_settings_committed", category: "agent_configuration", severity: "medium",
            title: "Personal Claude Code settings are committed", file: entry.path, excerpt: "",
            evidence: { "kind" => entry.kind },
            remediation: "Remove the file from git and add it to .gitignore. settings.local.json is meant " \
                         "for one developer, and once committed it grants its permissions to everyone."
          )
        end
      end
    end
  end
end
