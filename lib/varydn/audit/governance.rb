module Varydn
  module Audit
    # The deterministic adversarial checks: each asks whether a pull request
    # from a coding agent could reach the default branch without the review
    # the organization believes it requires, and answers with a concrete
    # scenario. A check whose inputs could not be read says so and why; it
    # never passes for want of evidence.
    class Governance
      STATUSES = %w[failed passed not_evaluated not_applicable].freeze

      Result = Data.define(:id, :title, :status, :reason, :findings) do
        def initialize(id:, title:, status:, reason: nil, findings: [])
          raise ArgumentError, "unknown status #{status}" unless STATUSES.include?(status)

          super
        end

        def as_json
          { "id" => id, "title" => title, "status" => status, "reason" => reason, "findings" => findings.size }
        end
      end

      def self.checks
        [
          SensitivePathUnowned, CodeOwnerReviewNotRequired, NoRequiredApprovals, BotApprovalObserved,
          AdminBypass, AgentChangeUnreviewed, StaleApprovalsKept, NoRequiredStatusChecks, AgentShellWithoutDeny
        ]
      end

      def initialize(subject, checks: self.class.checks)
        @context = Context.new(subject)
        @checks = checks
      end

      def results
        @results ||= @checks.map { |check| check.new(@context).call }
      end

      def findings
        results.flat_map(&:findings)
      end

      def as_json
        results.map(&:as_json)
      end
    end
  end
end
