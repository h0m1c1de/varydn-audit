module Varydn
  module Audit
    class CLI
      # The GitHub part of `assess`: which repository to read, with what
      # client, and the one line the operator sees about it.
      class GithubStep
        def initialize(settings, stdout:, stderr:, client: nil)
          @settings = settings
          @stdout = stdout
          @stderr = stderr
          @client = client
        end

        # The token is resolved only once there is a repository to read, so a
        # checkout with no GitHub remote never asks gh for one.
        def collection(path)
          return Github::Collection.skipped("--no-github was given") unless @settings[:github]

          slug = @settings[:slug] || Github::Remote.slug(path)
          return Github::Collection.skipped("origin is not a github.com remote; pass --github OWNER/NAME") unless slug

          Github::Collection.new(client: @client || build_client, slug:)
        rescue Github::Error => error
          Github::Collection.skipped(error.message)
        end

        def report(github)
          return unless @settings[:github]
          return @stderr.puts("GitHub not evaluated: #{github["reason"]}") unless github["status"] == "evaluated"

          protection = github["branch_protection"]
          @stdout.puts "GitHub #{github["repository"]}: #{protection["branch"]} is #{protection["status"].tr("_",
                                                                                                             " ")}" \
                       "#{plan_note(protection)}#{gaps(protection["not_readable"].size)}"
        end

        private

        def build_client
          output = @settings[:output]
          cache = Github::Cache.new(output, refresh: @settings[:refresh]) if output
          Github::Client.new(credential: Github::Credential.resolve, cache:)
        end

        def plan_note(protection)
          return "" unless protection.dig("classic", "state") == "unavailable_on_plan"

          " (GitHub's plan for this repository does not enforce protection)"
        end

        def gaps(count)
          return "" if count.zero?

          ", #{count} #{count == 1 ? "part" : "parts"} not readable with this token"
        end
      end
    end
  end
end
