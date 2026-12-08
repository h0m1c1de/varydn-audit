module Varydn
  module Audit
    module Github
      # Pull requests merged into the default branch inside the window, with
      # their reviews, commits and changed files.
      #
      # The list is read newest update first and stops at the first pull
      # request last updated before the window, since a merge inside the
      # window updates it. Each pull request then costs exactly three list
      # requests (more only for a further page), which the specs count.
      class MergedPulls
        FILES_LIMIT = 3000
        COMMITS_LIMIT = 250

        def initialize(client, slug, branch, window)
          @client = client
          @slug = slug
          @branch = branch
          @window = window
        end

        def pulls
          @pulls ||= candidates.map { |item| read(item) }
                               .sort_by { |pull| [ pull.merged_at, pull.number ] }.reverse
        end

        def as_json
          {
            "since" => @window.since.iso8601, "max_pulls" => @window.max_pulls,
            "reached_max_pulls" => pulls.size == @window.max_pulls, "count" => pulls.size,
            "pulls" => pulls.map(&:as_json)
          }
        end

        private

        def candidates
          @client.paginate("repos/#{@slug}/pulls", state: "closed", base: @branch, sort: "updated", direction: "desc")
                 .take_while { |item| @window.cover?(item["updated_at"]) }
                 .select { |item| @window.cover?(item["merged_at"]) }
                 .first(@window.max_pulls)
        end

        def read(item)
          path = "repos/#{@slug}/pulls/#{item.fetch("number")}"
          PullRequest.from_api(item, slug: @slug, reviews: @client.paginate("#{path}/reviews").to_a,
                                     commits: @client.paginate("#{path}/commits").to_a,
                                     files: @client.paginate("#{path}/files").to_a)
        end
      end
    end
  end
end
