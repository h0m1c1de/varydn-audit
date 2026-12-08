require "open3"

module Varydn
  module Audit
    module Github
      # The token, held so that it cannot be printed by accident. It comes from
      # GITHUB_TOKEN or `gh auth token`, never a flag, because flags land in
      # shell history and process listings. It is never written anywhere.
      class Credential
        MISSING = "no GitHub token: set GITHUB_TOKEN to a read-only token, or sign in with `gh auth login`".freeze

        def self.resolve(env: ENV, gh_token: method(:gh_auth_token))
          token = env["GITHUB_TOKEN"].to_s.strip
          token = gh_token.call.to_s.strip if token.empty?
          raise Error, MISSING if token.empty?

          new(token)
        end

        # The token arrives on gh's stdout and never on a command line. stderr
        # is discarded: gh names the account there, and a failure is reported
        # as MISSING rather than in gh's words.
        def self.gh_auth_token
          output, _error, status = Open3.capture3("gh", "auth", "token", "--hostname", "github.com")
          status.success? ? output : nil
        rescue Errno::ENOENT
          nil
        end

        def initialize(token)
          raise ArgumentError, "token is empty" if token.to_s.empty?

          @token = token.to_s.dup.freeze
        end

        def authorization
          "Bearer #{@token}"
        end

        # Every message that leaves the client passes through here, so a token
        # echoed by a proxy, an exception or GitHub itself is never shown.
        def scrub(text)
          text.to_s.gsub(@token, "[REDACTED]")
        end

        def inspect
          "#<#{self.class.name} [REDACTED]>"
        end
        alias to_s inspect
      end
    end
  end
end
