require "yaml"

module Varydn
  module Audit
    # Signals that an AI coding agent was involved in a merged pull request,
    # matched against data/agents.yml. A signal is evidence of involvement,
    # never of authorship: an agent can be named in a trailer it did not
    # earn, and a person can work on an agent's branch. Each signal states
    # its strength so the reader can weigh it.
    #
    # GitHub's `performed_via_github_app` is not read: it lives on the issue
    # timeline, which would cost a request per pull request.
    class AgentSignals
      PATH = File.expand_path("../../../data/agents.yml", __dir__)
      CO_AUTHOR = "co-authored-by".freeze
      TRAILER_EMAIL = /<(?<email>[^<>\s]+)>\s*\z/

      Agent = Data.define(:id, :name, :logins, :trailer_emails, :branch_prefixes, :body_markers)

      Signal = Data.define(:signal, :strength, :agent, :evidence) do
        def as_json
          to_h.transform_keys(&:to_s)
        end
      end

      def self.default
        @default ||= new(YAML.safe_load_file(PATH, aliases: false))
      end

      attr_reader :agents

      def initialize(vocabulary)
        @agents = vocabulary.fetch("agents").map do |id, definition|
          Agent.new(id:, name: definition.fetch("name"),
                    **%i[logins trailer_emails branch_prefixes body_markers].to_h do |key|
                      [ key, definition.fetch(key.to_s).map(&:downcase).freeze ]
                    end)
        end.freeze
        @automation = vocabulary.fetch("automation").map(&:downcase).freeze
      end

      def for(pull)
        signals = bot_actors(pull) + co_author_trailers(pull) + branch_prefix(pull) + body_markers(pull)
        signals.uniq.sort_by { |signal| [ signal.strength == "strong" ? 0 : 1, signal.signal, signal.evidence ] }
      end

      # The report's view of one pull request: whether involvement was
      # detected, by which agents, and every signal that fired.
      def involvement(pull)
        signals = self.for(pull)
        {
          "status" => signals.any? ? "detected" : "none_detected",
          "agents" => signals.filter_map(&:agent).uniq.sort,
          "signals" => signals.map(&:as_json)
        }
      end

      # Whether a commit credits a known agent as co-author: its author ran
      # the agent for that commit.
      def agent_co_authored?(commit)
        trailer_agents(commit).any?
      end

      def name_of(agent_id)
        agents.find { |agent| agent.id == agent_id }&.name
      end

      def bot?(login, type)
        type == "Bot" || login.to_s.downcase.end_with?("[bot]")
      end

      def automation?(login)
        @automation.include?(login.to_s.downcase)
      end

      private

      def bot_actors(pull)
        actors(pull).filter_map do |login, type, action|
          next unless login && bot?(login, type) && !automation?(login)

          Signal.new(signal: "bot_actor", strength: "strong", agent: agent_with_login(login)&.id,
                     evidence: "#{login} #{action}")
        end
      end

      def actors(pull)
        [ [ pull.author, pull.author_type, "opened the pull request" ] ] +
          pull.commits.flat_map do |commit|
            [ [ commit.author, commit.author_type, "authored commit #{commit.sha[0, 7]}" ],
              [ commit.committer, commit.committer_type, "committed commit #{commit.sha[0, 7]}" ] ]
          end
      end

      def co_author_trailers(pull)
        pull.commits.flat_map do |commit|
          trailer_agents(commit).map do |trailer, agent|
            Signal.new(signal: "co_author_trailer", strength: "weak", agent: agent.id,
                       evidence: "commit #{commit.sha[0, 7]}: #{trailer["key"]}: #{trailer["value"]}")
          end
        end
      end

      def trailer_agents(commit)
        commit.trailers.filter_map do |trailer|
          next unless trailer["key"].casecmp?(CO_AUTHOR)

          agent = agent_with_email(trailer["value"][TRAILER_EMAIL, :email])
          [ trailer, agent ] if agent
        end
      end

      def branch_prefix(pull)
        branch = pull.head_ref.to_s.downcase
        agents.filter_map do |agent|
          next unless agent.branch_prefixes.any? { |prefix| branch.start_with?(prefix) }

          Signal.new(signal: "branch_prefix", strength: "weak", agent: agent.id,
                     evidence: "head branch #{pull.head_ref}")
        end
      end

      def body_markers(pull)
        body = pull.body.to_s.downcase
        agents.flat_map do |agent|
          agent.body_markers.select { |marker| body.include?(marker) }.map do |marker|
            Signal.new(signal: "body_marker", strength: "weak", agent: agent.id,
                       evidence: "the description contains \"#{marker}\"")
          end
        end
      end

      def agent_with_login(login)
        agents.find { |agent| agent.logins.include?(login.downcase) }
      end

      def agent_with_email(email)
        email && agents.find { |agent| agent.trailer_emails.include?(email.downcase) }
      end
    end
  end
end
