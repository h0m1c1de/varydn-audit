module Varydn
  module Audit
    class Governance
      # 9. Claude Code may run any shell command, and the project denies it
      # nothing among the sensitive files.
      class AgentShellWithoutDeny < Check
        ID = "agent_shell_without_deny".freeze
        TITLE = "An agent with unrestricted shell access is denied no sensitive file".freeze
        SEVERITY = "high".freeze
        DENY_TOOLS = %w[Read Edit Write].freeze

        def call
          unjudged || judge_denies
        end

        private

        def unjudged
          return not_applicable("The repository has no Claude Code settings") if settings.empty?
          return passed("No settings give Claude Code an unrestricted shell") unless unrestricted?

          not_applicable("No sensitive files were found") if context.sensitive_files.empty?
        end

        def judge_denies
          exposed = exposures { |file| !denied?(file) }
          exposed.empty? ? passed : failed(exposed.map { |exposure| undenied(exposure) })
        end

        def settings
          @settings ||= context.subject.agent_configuration.entries.select do |entry|
            Checks::ClaudeSettings::SETTINGS_KINDS.include?(entry.kind) && entry.parsed?
          end
        end

        def unrestricted?
          settings.any? do |entry|
            permissions = entry.summary["permissions"]
            permissions["default_mode"] == "bypassPermissions" ||
              permissions["allow"].any? { |rule| Checks::ClaudeSettings.unrestricted_shell?(rule) }
          end
        end

        def denies
          @denies ||= Checks::ClaudeSettings.root_denies(settings)
        end

        def denied?(file)
          denies.any? { |rule| Checks::ClaudeSettings.denies_read?(rule, file, tools: DENY_TOOLS) }
        end

        def undenied(exposure)
          finding(
            file: exposure.example,
            scenario: "Claude Code may run any shell command here and no deny rule names " \
                      "#{code(exposure.example)} (#{exposure.label}), so a session could rewrite it and open the " \
                      "PR itself.",
            evidence: { "sensitive_category" => exposure.category, "undenied_files" => exposure.files.first(20),
                        "undenied_count" => exposure.files.size },
            remediation: "Replace the unrestricted Bash rule with the commands the project needs, and add " \
                         "`Edit(./#{exposure.example})` style deny rules for sensitive files in .claude/settings.json."
          )
        end
      end
    end
  end
end
