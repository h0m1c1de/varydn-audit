module Varydn
  module Audit
    # What an assessment is about, handed to every check. Each part is built
    # once on first use, so checks that share an input do not reparse it.
    class Subject
      attr_reader :repository, :github

      # `github` is a Github::Collection, or a skipped one when GitHub is not
      # read. It is collected on first use, like everything else here.
      def initialize(repository, github: Github::Collection.skipped("GitHub was not read"))
        @repository = repository
        @github = github
      end

      def agent_configuration
        @agent_configuration ||= AgentConfiguration.new(repository)
      end

      def schema
        @schema ||= Schema.new(repository)
      end

      def models
        @models ||= Models.new(repository, schema:)
      end

      def sensitive_columns
        @sensitive_columns ||= SensitiveColumns.new(schema, models)
      end

      def pull_request_review
        @pull_request_review ||= PullRequestReview.new(github, sensitive_paths:)
      end

      def governance
        @governance ||= Governance.new(self)
      end

      # The adversarial checks' results, when they ran.
      def governance_results
        @governance ? @governance.as_json : []
      end

      def sensitive_paths
        @sensitive_paths ||= SensitivePaths.new(repository, sensitive_columns:)
      end

      # The sensitive path map with every input that could not be read.
      def sensitive_path_map
        sensitive_paths.as_json(problems: [ *schema.problems, *models.problems, *sensitive_paths.problems ])
      end
    end
  end
end
