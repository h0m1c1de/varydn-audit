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
        subject = Subject.new(Repository.new(@root))
        findings = @checks.flat_map { |check| check.call(subject) }

        report(subject, findings, started_at)
      end

      private

      def report(subject, findings, started_at)
        repository = subject.repository
        agent_configuration = subject.agent_configuration.as_json

        Report.new(root: @root, findings:, started_at:, finished_at: @clock.call, files_scanned: repository.files.size,
                   skipped: repository.skipped, agent_configuration:)
      end
    end
  end
end
