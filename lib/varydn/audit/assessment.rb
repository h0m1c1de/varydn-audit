module Varydn
  module Audit
    class Assessment
      def initialize(root, checks:, clock: -> { Time.now })
        @root = Pathname(root).expand_path
        @checks = checks
        @clock = clock
      end

      def run
        raise Error, "#{@root} does not exist" unless @root.exist?
        raise Error, "#{@root} is not a directory" unless @root.directory?

        started_at = @clock.call
        findings = @checks.flat_map { |check| check.call(@root) }

        Report.new(root: @root, findings:, started_at:, finished_at: @clock.call)
      end
    end
  end
end
