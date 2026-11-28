module Varydn
  module Audit
    class MarkdownReport
      # The fixed prose of report.md, kept apart from the rendering so it can
      # be reviewed as copy.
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

        NOT_EVALUATED = {
          "Sensitive path map" => "Not evaluated by this version. It will classify PHI, PII and payment columns, " \
                                  "authentication, authorization and encryption code.",
          "Pull request sample" => "Not evaluated by this version. It requires GitHub collection with a " \
                                   "read-only token.",
          "Control mapping" => "Not evaluated by this version."
        }.freeze

        LIMITATIONS = [
          "The assessment ran on the operator's machine and uploaded nothing. This report leaves it only " \
          "when the operator shares it.",
          "In a git checkout only tracked files were read. Gitignored files, including `.env`, were not opened.",
          "Checks are deterministic rules. No language model read the repository.",
          "Secret values are masked in this report. Masked excerpts and fingerprints cannot recover them.",
          "Claude Code managed and user settings live outside the repository and were not visible. A path " \
          "reported as not denied may still be denied there.",
          "Instruction checks match a published phrase vocabulary. Paraphrased instructions can be missed, " \
          "and a match is evidence for a reviewer to confirm, not a conclusion."
        ].freeze
      end
    end
  end
end
