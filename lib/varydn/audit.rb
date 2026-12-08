require "pathname"

module Varydn
  module Audit
    class Error < StandardError; end

    # Checks run by `assess`. Each responds to #call(repository) and returns findings.
    def self.checks
      []
    end
  end
end

require_relative "audit/version"
require_relative "audit/severity"
require_relative "audit/redaction"
require_relative "audit/finding"
require_relative "audit/report"
require_relative "audit/report_writer"
require_relative "audit/git_index"
require_relative "audit/repository"
require_relative "audit/assessment"
require_relative "audit/cli"
