module Varydn
  module Audit
    # What an assessment is about, handed to every check. Each part is built
    # once on first use, so checks that share an input do not reparse it.
    class Subject
      attr_reader :repository

      def initialize(repository)
        @repository = repository
      end

      def agent_configuration
        @agent_configuration ||= AgentConfiguration.new(repository)
      end

      def schema
        @schema ||= Schema.new(repository)
      end
    end
  end
end
