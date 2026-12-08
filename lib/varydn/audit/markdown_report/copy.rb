module Varydn
  module Audit
    class MarkdownReport
      # The fixed prose of the reports, kept apart from the rendering so it
      # can be reviewed as copy. report.html uses the same text.
      module Copy
        KIND_LABELS = {
          "claude_instructions" => "Claude Code instructions",
          "agents_instructions" => "AGENTS.md instructions",
          "claude_settings" => "Claude Code settings",
          "claude_local_settings" => "Claude Code personal settings",
          "mcp_config" => "MCP servers",
          "cursor_rule" => "Cursor rule",
          "cursor_legacy_rules" => "Cursor rules (legacy)",
          "copilot_instructions" => "Copilot instructions",
          "copilot_path_instructions" => "Copilot path instructions",
          "claude_approvals" => "Claude approvals policy",
          "codeowners" => "CODEOWNERS"
        }.freeze

        CHECK_STATUS_LABELS = {
          "failed" => "Failed",
          "passed" => "Passed",
          "not_evaluated" => "Could not evaluate",
          "not_applicable" => "Not applicable"
        }.freeze

        CONTROLS_INTRO = "Each finding is listed against the controls it is relevant to. A listing is not a " \
                         "determination that a control is met or failed; that judgment belongs to the auditor.".freeze

        SENSITIVE_PATHS_INTRO = "Files where a change is security sensitive, with the evidence for each. The " \
                                "policy checks and the pull request sample are measured against this map.".freeze

        LIMITATIONS = [
          "The assessment ran on the operator's machine and uploaded nothing. This report leaves it only " \
          "when the operator shares it.",
          "In a git checkout only tracked files were read. Gitignored files, including `.env`, were not opened.",
          "Checks are deterministic rules. No language model read the repository.",
          "Secret values are masked in this report. Masked excerpts and fingerprints cannot recover them.",
          "Claude Code managed and user settings live outside the repository and were not visible. A path " \
          "reported as not denied may still be denied there.",
          "Instruction checks match a published phrase vocabulary. Paraphrased instructions can be missed, " \
          "and a match is evidence for a reviewer to confirm, not a conclusion.",
          "Agent involvement is detected by signals and never asserted. A strong signal is an account GitHub " \
          "marks as automated acting on the pull request. A weak signal is text anyone can type: a co-author " \
          "trailer, a branch name or a marker in the description. An agent that leaves no signal is not seen.",
          "Only pull requests merged into the default branch within the window were read, newest first, up " \
          "to the cap. GitHub lists at most 3,000 files of a pull request; a longer list is marked truncated.",
          "Branch protection and rulesets were read as they stand at the time of the assessment, not as they " \
          "stood when each pull request merged.",
          "The sensitive path map is built from the bundle, the code that uses security gems, conventional " \
          "locations and the database schema. Sensitive code outside those is not on the map. A pull request " \
          "touches a lockfile sensitively only when its diff changes a security gem's lines, so routine " \
          "dependency updates are not counted; a lockfile diff GitHub does not show is counted."
        ].freeze

        NO_NOTES = "None provided.".freeze
      end
    end
  end
end
