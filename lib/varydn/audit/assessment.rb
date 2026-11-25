module Varydn
  module Audit
    class Assessment
      Result = Data.define(:root, :findings) do
        def fails?(threshold)
          findings.any? { |finding| Severity.at_least?(finding.severity, threshold) }
        end
      end

      def initialize(root, checks:)
        @root = Pathname(root).expand_path
        @checks = checks
      end

      def run
        raise Error, "#{@root} does not exist" unless @root.exist?
        raise Error, "#{@root} is not a directory" unless @root.directory?

        Result.new(root: @root, findings: @checks.flat_map { |check| check.call(@root) })
      end
    end
  end
end
