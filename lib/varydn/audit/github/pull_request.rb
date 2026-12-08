module Varydn
  module Audit
    module Github
      # A merged pull request as the checks need it: who opened it, who
      # reviewed which commit, the commits with their authors and trailers,
      # and the files it changed. GitHub returns at most FILES_LIMIT files
      # and COMMITS_LIMIT commits for one pull request; reaching either is
      # recorded as truncated rather than read as the whole.
      PullRequest = Data.define(
        :number, :title, :body, :author, :author_type, :head_ref, :head_repository, :from_fork, :head_sha,
        :created_at, :merged_at, :reviews, :commits, :files
      ) do
        def self.from_api(item, slug:, reviews:, commits:, files:)
          new(number: item.fetch("number"), title: item["title"].to_s, body: item["body"].to_s,
              author: Github.login(item["user"]), author_type: item.dig("user", "type"),
              created_at: item["created_at"], merged_at: item["merged_at"], **head(item.fetch("head", {}), slug),
              **details(reviews, commits, files))
        end

        def self.details(reviews, commits, files)
          { reviews: reviews.map { |review| Review.from_api(review) },
            commits: commits.map { |commit| Commit.from_api(commit) },
            files: files.map { |file| ChangedFile.from_api(file) } }
        end

        # A head repository that has since been deleted is null, and counted
        # as a fork: it was never a branch of this repository.
        def self.head(head, slug)
          repository = head.dig("repo", "full_name")
          { head_ref: head["ref"], head_sha: head["sha"], head_repository: repository, from_fork: repository != slug }
        end

        def files_truncated?
          files.size >= MergedPulls::FILES_LIMIT
        end

        def commits_truncated?
          commits.size >= MergedPulls::COMMITS_LIMIT
        end

        # The body is left out: it is free text a person may have pasted
        # anything into, and the checks that read it report what matched.
        def as_json
          to_h.except(:body, :reviews, :commits, :files).transform_keys(&:to_s).merge(
            "reviews" => reviews.map { |review| review.to_h.transform_keys(&:to_s) },
            "commits" => commits.map(&:as_json), "commits_truncated" => commits_truncated?,
            "files" => files.map(&:as_json), "files_truncated" => files_truncated?
          )
        end
      end

      Review = Data.define(:id, :reviewer, :reviewer_type, :state, :commit_id, :submitted_at) do
        def self.from_api(review)
          new(id: review["id"], reviewer: Github.login(review["user"]), reviewer_type: review.dig("user", "type"),
              state: review["state"], commit_id: review["commit_id"], submitted_at: review["submitted_at"])
        end
      end

      # `author` and `committer` are GitHub accounts, nil when the commit's
      # email matches none; the names are what git recorded.
      Commit = Data.define(
        :sha, :author, :author_type, :author_name, :committer, :committer_type, :committer_name,
        :authored_at, :committed_at, :verified, :trailers
      ) do
        def self.from_api(commit)
          details = commit.fetch("commit", {})
          new(sha: commit["sha"], author: commit.dig("author", "login"), author_type: commit.dig("author", "type"),
              author_name: details.dig("author", "name"), committer: commit.dig("committer", "login"),
              committer_type: commit.dig("committer", "type"), committer_name: details.dig("committer", "name"),
              authored_at: details.dig("author", "date"), committed_at: details.dig("committer", "date"),
              verified: details.dig("verification", "verified") == true, trailers: Trailers.parse(details["message"]))
        end

        def as_json
          to_h.transform_keys(&:to_s)
        end
      end

      ChangedFile = Data.define(:path, :status, :previous_path) do
        def self.from_api(file)
          new(path: file.fetch("filename"), status: file["status"], previous_path: file["previous_filename"])
        end

        def as_json
          { "path" => path, "status" => status, "previous_path" => previous_path }.compact
        end
      end
    end
  end
end
