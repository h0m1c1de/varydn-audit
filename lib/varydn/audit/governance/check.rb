module Varydn
  module Audit
    class Governance
      # One adversarial check. Subclasses set ID, TITLE and SEVERITY and
      # answer #call with a Result. The scenario is the finding's excerpt,
      # and whole in its evidence, since an excerpt is cut at 200 characters.
      class Check
        def initialize(context)
          @context = context
        end

        def call
          raise NotImplementedError, "#{self.class} must answer #call"
        end

        private

        attr_reader :context

        def passed(reason = nil)
          result("passed", reason)
        end

        def failed(findings)
          result("failed", nil, findings:)
        end

        def not_evaluated(reason)
          result("not_evaluated", reason)
        end

        def not_applicable(reason)
          result("not_applicable", reason)
        end

        def result(status, reason, findings: [])
          Result.new(id: self.class::ID, title: self.class::TITLE, status:, reason:, findings:)
        end

        def finding(file:, scenario:, remediation:, evidence: {})
          Finding.new(rule_id: "governance.#{self.class::ID}", category: "review_policy",
                      severity: self.class::SEVERITY, title: self.class::TITLE, file:, excerpt: scenario,
                      remediation:, evidence: { "scenario" => scenario }.merge(evidence))
        end

        # Passed when the effective protection meets the requirement, not
        # evaluated when an unreadable part could hold it, else failed with
        # the findings the block builds.
        def judge(requirement)
          state, reason = context.requirement(&requirement)
          return passed if state == :met
          return not_evaluated(reason) if state == :unknown

          failed(Array(yield))
        end

        Exposure = Data.define(:category, :label, :files, :example)

        # Sensitive files the block keeps, by category, leaving out
        # categories with none. Each category names an example file, one no
        # earlier category named where it can, so a file sensitive in two
        # ways does not stand for both.
        def exposures(&keep)
          named = []
          exposed_files(&keep).map do |category, files|
            example = files.find { |file| !named.include?(file) } || files.first
            named << example
            Exposure.new(category:, label: SensitivePaths::Rules.default.categories.fetch(category), files:, example:)
          end
        end

        def exposed_files(&keep)
          grouped = Hash.new { |hash, category| hash[category] = [] }
          context.sensitive_files.each { |entry, files| grouped[entry.category].concat(files.select(&keep)) }
          grouped.transform_values(&:uniq).reject { |_category, files| files.empty? }
        end

        def agent
          context.agent
        end

        def branch
          context.branch
        end

        def pull_requests(count)
          "#{count} merged pull request#{"s" unless count == 1}"
        end

        def code(path)
          "`#{path}`"
        end
      end
    end
  end
end
