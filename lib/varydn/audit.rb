require "pathname"

module Varydn
  module Audit
    class Error < StandardError; end

    # Checks run by `assess`. Each responds to #call(subject) and returns findings.
    def self.checks
      [ ->(subject) { subject.agent_configuration.findings }, Checks::ClaudeSettings, Checks::ReviewBypass ]
    end
  end
end

require_relative "audit/version"
require_relative "audit/severity"
require_relative "audit/redaction"
require_relative "audit/finding"
require_relative "audit/report"
require_relative "audit/markdown_report/copy"
require_relative "audit/markdown_report"
require_relative "audit/report_writer"
require_relative "audit/git_index"
require_relative "audit/repository"
require_relative "audit/secrets"
require_relative "audit/secrets/rules"
require_relative "audit/agent_configuration"
require_relative "audit/agent_configuration/entry"
require_relative "audit/agent_configuration/documents"
require_relative "audit/agent_configuration/front_matter"
require_relative "audit/agent_configuration/summaries"
require_relative "audit/agent_configuration/claude_summaries"
require_relative "audit/syntax"
require_relative "audit/schema"
require_relative "audit/schema/ruby_reader"
require_relative "audit/schema/sql_tokens"
require_relative "audit/schema/sql_reader"
require_relative "audit/inflector"
require_relative "audit/vocabulary"
require_relative "audit/models"
require_relative "audit/models/model_file"
require_relative "audit/sensitive_columns"
require_relative "audit/sensitive_paths"
require_relative "audit/sensitive_paths/rules"
require_relative "audit/sensitive_paths/bundle"
require_relative "audit/sensitive_paths/code_scan"
require_relative "audit/subject"
require_relative "audit/github"
require_relative "audit/github/credential"
require_relative "audit/github/response"
require_relative "audit/github/retry_policy"
require_relative "audit/github/cache"
require_relative "audit/github/client"
require_relative "audit/github/remote"
require_relative "audit/github/requirements"
require_relative "audit/github/classic_protection"
require_relative "audit/github/ruleset"
require_relative "audit/github/branch_protection"
require_relative "audit/github/collection"
require_relative "audit/checks/claude_settings"
require_relative "audit/checks/review_bypass"
require_relative "audit/assessment"
require_relative "audit/cli"
require_relative "audit/cli/github_step"
