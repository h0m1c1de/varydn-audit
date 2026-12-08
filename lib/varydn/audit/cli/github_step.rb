module Varydn
  module Audit
    class CLI
      # The GitHub part of `assess`: which repository to read, with what
      # client, and the one line the operator sees about it.
      class GithubStep
        DEFAULTS = {
          github: true, slug: nil, refresh: false,
          since: Github::Window::DEFAULT_DAYS, max_pulls: Github::Window::DEFAULT_MAX_PULLS
        }.freeze

        def self.define_options(options, settings)
          options.on("--github OWNER/NAME", "Read branch protection and merged pull requests of OWNER/NAME. " \
                                            "Default: the origin remote") do |slug|
            raise OptionParser::InvalidArgument, "--github #{slug} is not OWNER/NAME" unless Github::Remote.valid?(slug)

            settings[:slug] = slug
          end
          options.on("--no-github", "Assess the checkout only, without reading GitHub") { settings[:github] = false }
          options.on("--refresh", "Ask GitHub again rather than reading responses cached in the output directory") do
            settings[:refresh] = true
          end
          define_history_options(options, settings)
        end

        def self.define_history_options(options, settings)
          options.on("--since DAYS|DATE", "Read pull requests merged in the last DAYS days or since DATE. " \
                                          "Default: #{Github::Window::DEFAULT_DAYS}") do |since|
            settings[:since] = since
          end
          options.on("--max-prs N", Integer, "Read at most N merged pull requests, newest first. " \
                                             "Default: #{Github::Window::DEFAULT_MAX_PULLS}") do |count|
            settings[:max_pulls] = count
          end
        end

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

          client = @client || build_client
          announce(slug)
          Github::Collection.new(client:, slug:, window: @settings[:window])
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

        # Reading a few hundred pull requests takes minutes, so say so before
        # the wait rather than look hung. On stderr, which carries progress.
        def announce(slug)
          window = @settings[:window]
          @stderr.puts "Reading #{slug} from GitHub: branch protection and up to #{window.max_pulls} pull requests " \
                       "merged since #{window.since.to_date.iso8601}. This can take a few minutes."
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
