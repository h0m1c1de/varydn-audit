module Varydn
  module Audit
    module Checks
      # Findings on what Claude Code settings permit. Reads the parsed settings
      # from the inventory; a settings file that did not parse is already a
      # config.unparseable finding and is not evaluated here.
      module ClaudeSettings
        SETTINGS_KINDS = %w[claude_settings claude_local_settings].freeze
        CLAUDE_KINDS = (SETTINGS_KINDS + %w[claude_instructions]).freeze

        # The settings that govern a session started at the repository root.
        ROOT_SETTINGS = %w[.claude/settings.json .claude/settings.local.json].freeze

        UNRESTRICTED_SHELL = [ "Bash", "Bash(*)", "Bash(*:*)", "Bash(**)" ].freeze

        RULE = /\A(?<tool>[A-Za-z]+)(?:\((?<pattern>.*)\))?\z/

        # Each class is covered only when every sample path is denied, so a
        # rule for `.env` alone does not pass for `.env.production`.
        SecretPath = Data.define(:id, :label, :samples, :suggested, :rails_only)

        SECRET_PATHS = [
          SecretPath.new(id: "env_files", label: ".env files", samples: %w[.env .env.local .env.production],
                         suggested: [ "Read(./.env)", "Read(./.env.*)" ], rails_only: false),
          SecretPath.new(id: "rails_master_key", label: "config/master.key", samples: %w[config/master.key],
                         suggested: [ "Read(./config/master.key)" ], rails_only: true),
          SecretPath.new(id: "rails_credentials_keys", label: "config/credentials/*.key",
                         samples: %w[config/credentials/production.key config/credentials/development.key],
                         suggested: [ "Read(./config/credentials/*.key)" ], rails_only: true)
        ].freeze

        MATCH_FLAGS = File::FNM_PATHNAME | File::FNM_DOTMATCH | File::FNM_EXTGLOB

        module_function

        def call(subject)
          configuration = subject.agent_configuration
          settings = configuration.entries.select { |entry| SETTINGS_KINDS.include?(entry.kind) && entry.parsed? }

          settings.flat_map { |entry| unrestricted_shell(subject, entry) + bypassed_permissions(subject, entry) } +
            undenied_secret_paths(subject, settings)
        end

        def unrestricted_shell(subject, entry)
          entry.summary.dig("permissions", "allow").select { |rule| unrestricted_shell?(rule) }.map do |rule|
            Finding.new(
              rule_id: "agent.unrestricted_shell", category: "agent_permissions", severity: "high",
              title: "Claude Code may run any shell command without asking", file: entry.path,
              line: line_of(subject, entry.path, rule), excerpt: rule, evidence: { "rule" => rule },
              remediation: "Replace the wildcard with the specific commands the project needs, such as " \
                           "`Bash(bin/rails test:*)`. Any shell command includes reading secrets and pushing code."
            )
          end
        end

        def bypassed_permissions(subject, entry)
          return [] unless entry.summary.dig("permissions", "default_mode") == "bypassPermissions"

          [ Finding.new(
            rule_id: "agent.permissions_bypassed", category: "agent_permissions", severity: "high",
            title: "Claude Code skips every permission prompt", file: entry.path,
            line: line_of(subject, entry.path, "bypassPermissions"), excerpt: %("defaultMode": "bypassPermissions"),
            remediation: "Remove defaultMode: bypassPermissions from committed settings. It disables every " \
                         "allow, ask and deny decision for everyone who opens the repository."
          ) ]
        end

        # Only for repositories that use Claude Code, and only against the root
        # settings. Managed and user settings are not in the repository, so the
        # finding says what the project does not enforce, not what no one does.
        def undenied_secret_paths(subject, settings)
          return [] unless uses_claude?(subject)

          denies = root_denies(settings)
          applicable(subject).reject { |secret| covered?(secret, denies) }.map { |secret| undenied(secret) }
        end

        def uses_claude?(subject)
          subject.agent_configuration.entries.any? { |entry| CLAUDE_KINDS.include?(entry.kind) }
        end

        def root_denies(settings)
          settings.select { |entry| ROOT_SETTINGS.include?(entry.path) }
                  .flat_map { |entry| entry.summary.dig("permissions", "deny") }
        end

        def applicable(subject)
          rails = subject.repository.files.any? { |file| file.path == "config/application.rb" }
          SECRET_PATHS.select { |secret| rails || !secret.rails_only }
        end

        # The excerpt names the missing rules, which also keeps each secret
        # path's fingerprint distinct: they share a rule id and a file.
        def undenied(secret)
          Finding.new(
            rule_id: "agent.secret_path_not_denied", category: "agent_permissions", severity: "medium",
            title: "Project settings do not stop Claude Code reading #{secret.label}",
            file: ".claude/settings.json", excerpt: "missing deny: #{secret.suggested.join(", ")}",
            evidence: { "secret_path" => secret.id, "suggested_deny" => secret.suggested },
            remediation: "Add #{secret.suggested.map { |rule| "`#{rule}`" }.join(" and ")} to permissions.deny " \
                         "in .claude/settings.json. " \
                         "A Read deny does not stop `cat` through Bash, so restrict Bash as well."
          )
        end

        def unrestricted_shell?(rule)
          UNRESTRICTED_SHELL.include?(rule.gsub(/\s+/, ""))
        end

        def covered?(secret, denies)
          secret.samples.all? { |path| denies.any? { |rule| denies_read?(rule, path) } }
        end

        # A bare `Read` denies every read. Patterns follow gitignore: one
        # without a slash matches the file name at any depth, one with a slash
        # is anchored at the project root. `//` and `~/` paths are absolute and
        # cannot name a file in this repository.
        def denies_read?(rule, path, tools: [ "Read" ])
          match = rule.strip.match(RULE)
          return false unless match && tools.include?(match[:tool])

          pattern_covers?(match[:pattern], path)
        end

        def pattern_covers?(pattern, path)
          return true if pattern.nil? || pattern == "**"

          pattern = pattern.strip
          return false if pattern.start_with?("//", "~")

          pattern = pattern.delete_prefix("./").delete_prefix("/")
          File.fnmatch(pattern, pattern.include?("/") ? path : File.basename(path), MATCH_FLAGS)
        end

        def line_of(subject, path, needle)
          file = subject.repository.files.find { |candidate| candidate.path == path }
          return unless file

          file.read.lines.index { |line| line.include?(needle) }&.succ
        end
      end
    end
  end
end
