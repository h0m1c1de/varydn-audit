module Varydn
  module Audit
    module Github
      # Everything read from GitHub for one repository, collected once. A
      # failure here never aborts the assessment: the local findings stand,
      # and the GitHub section says why it is missing.
      class Collection
        def self.skipped(reason)
          Skipped.new(reason)
        end

        Skipped = Data.define(:reason) do
          def as_json
            { "status" => "not_evaluated", "reason" => reason }
          end

          def evaluated?
            false
          end

          def close; end
        end

        attr_reader :slug

        def initialize(client:, slug:)
          @client = client
          @slug = slug
        end

        def as_json
          @as_json ||= collect_or_explain
        end

        def evaluated?
          as_json["status"] == "evaluated"
        end

        def close
          @client.close
        end

        private

        def collect
          repository = @client.get("repos/#{@slug}")
          branch = repository.fetch("default_branch")

          {
            "status" => "evaluated", "repository" => @slug, "visibility" => repository["visibility"],
            "default_branch" => branch,
            "branch_protection" => BranchProtection.new(@client, @slug, branch).as_json
          }
        rescue HTTPError => error
          raise unless error.not_readable? && error.path == "repos/#{@slug}"

          not_evaluated("#{@slug} is not visible to this token (GitHub answered #{error.status}). " \
                        "It needs Metadata: read on the repository")
        end

        # Anything else GitHub or the network throws leaves this section
        # unevaluated rather than costing the operator the local findings.
        def collect_or_explain
          collect
        rescue Error => error
          not_evaluated(error.message)
        end

        def not_evaluated(reason)
          { "status" => "not_evaluated", "repository" => @slug, "reason" => reason }
        end
      end
    end
  end
end
