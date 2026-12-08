module Varydn
  module Audit
    class Governance
      # What the checks read, gathered once: protection as GitHub reported
      # it, the merged pull requests, CODEOWNERS, the sensitive files, and
      # the agent a scenario should name.
      class Context
        AGENT_KINDS = {
          "claude_instructions" => "Claude Code", "claude_settings" => "Claude Code",
          "claude_local_settings" => "Claude Code", "cursor_rule" => "Cursor", "cursor_legacy_rules" => "Cursor",
          "copilot_instructions" => "GitHub Copilot", "copilot_path_instructions" => "GitHub Copilot"
        }.freeze
        REQUIREMENT_PARTS = [ "classic branch protection", "rulesets" ].freeze
        GENERIC_AGENT = "an AI coding agent".freeze

        attr_reader :subject

        def initialize(subject)
          @subject = subject
        end

        def github
          @github ||= subject.github.as_json
        end

        def github_reason
          github["reason"] || "GitHub was not read"
        end

        def evaluated?
          github["status"] == "evaluated"
        end

        def protection
          github["branch_protection"]
        end

        def branch
          github["default_branch"] || "the default branch"
        end

        def branch_location
          "github:branches/#{github["default_branch"] || "default"}"
        end

        def review
          subject.pull_request_review
        end

        def codeowners
          return @codeowners if defined?(@codeowners)

          @codeowners = Codeowners.from(subject.agent_configuration)
        end

        # Sensitive globs and the repository files each covers. A lockfile
        # names the gems, not code an agent edits to change behaviour.
        def sensitive_files
          @sensitive_files ||= subject.sensitive_paths.entries.reject { |entry| entry.glob.end_with?(".lock") }
                                      .to_h { |entry| [ entry, files_matching(entry.glob) ] }
                                      .reject { |_entry, files| files.empty? }
        end

        # The file a scenario names: a model holding sensitive data if there
        # is one, else the first sensitive file.
        def example_path
          entry = sensitive_files.keys.find { |candidate| candidate.category == "sensitive_data" } ||
                  sensitive_files.keys.first
          entry ? sensitive_files.fetch(entry).first : "any file"
        end

        # The agent seen most in merged pull requests, else the one the
        # repository configures, else a generic one.
        def agent
          @agent ||= observed_agent || configured_agent || GENERIC_AGENT
        end

        # Whether the effective protection meets a requirement: :met, :unmet,
        # or :unknown with the reason when what was unreadable could hold it.
        def requirement
          return [ :unknown, github_reason ] unless evaluated?

          effective = protection["effective"]
          return [ :met, nil ] if effective && yield(effective)

          unreadable = protection["not_readable"].select { |part| REQUIREMENT_PARTS.include?(part["part"]) }
          return [ :unknown, unreadable_reason(unreadable) ] if unreadable.any?

          [ :unmet, nil ]
        end

        def unreadable_reason(parts)
          parts.map { |part| "#{part["part"]} is not readable with this token (needs #{part["permission"]})" }
               .join("; ")
        end

        # Why the branch has no protection at all, or nil when it has some.
        def unprotected_reason
          return unless protection && protection["effective"].nil?

          if protection.dig("classic", "state") == "unavailable_on_plan"
            "GitHub's plan does not enforce protection on this private repository"
          else
            "#{branch} has no branch protection rule or ruleset"
          end
        end

        private

        def files_matching(glob)
          subject.repository.files.map(&:path).select do |path|
            File.fnmatch(glob, path, PullRequestReview::MATCH_FLAGS)
          end
        end

        def observed_agent
          return unless review.evaluated?

          agents = review.pulls.flat_map { |pull| review.involvement(pull)["agents"] }
          top = agents.tally.min_by { |agent_id, count| [ -count, agent_id ] }&.first
          top && AgentSignals.default.name_of(top)
        end

        def configured_agent
          subject.agent_configuration.entries.filter_map { |entry| AGENT_KINDS[entry.kind] }.min
        end
      end
    end
  end
end
