require "uri"

module Varydn
  module Audit
    # Read-only collection from the GitHub REST API. Everything here talks to
    # api.github.com and nothing else; see Github::Client.
    module Github
      HOST = "api.github.com".freeze

      class Error < Audit::Error; end

      # Raised before a socket is opened, for any URL that is not
      # https://api.github.com, including pagination links and redirects.
      class HostRefused < Error; end

      class RateLimited < Error; end

      # A response GitHub answered with a status the caller has to interpret,
      # such as a 404 on branch protection, which means either "not protected"
      # or "not visible to this token" depending on the message.
      class HTTPError < Error
        attr_reader :status, :path, :github_message, :accepted_permissions

        def initialize(status:, path:, github_message:, accepted_permissions:)
          @status = status
          @path = path
          @github_message = github_message
          @accepted_permissions = accepted_permissions
          super("GitHub answered #{status} for #{path}#{": #{github_message}" if github_message}")
        end

        def not_readable?
          [ 401, 403, 404 ].include?(status)
        end
      end

      module_function

      # The allowlist: the URI to request, or HostRefused before any socket.
      def api_uri(url)
        uri = URI(url)
        return uri if uri.scheme == "https" && uri.host == HOST && uri.port == 443 && uri.userinfo.nil?

        raise HostRefused, "refused a request to #{uri.scheme}://#{uri.host}: only https://#{HOST} is contacted"
      rescue URI::InvalidURIError
        raise HostRefused, "refused a request to an unparseable URL"
      end

      # GitHub's X-Accepted-GitHub-Permissions ("administration=read;
      # contents=read") as the names its token settings page shows.
      def permission_names(header)
        pairs = header.to_s.split(/[;,]/).map(&:strip).reject(&:empty?)
        return if pairs.empty?

        pairs.map do |pair|
          name, level = pair.split("=", 2)
          "#{name.split("_").map(&:capitalize).join(" ")}: #{level}"
        end.join(", ")
      end

      # A GitHub account's login. A deleted account comes back as null.
      def login(user)
        user ? user["login"] : "ghost"
      end

      def path_of(url)
        URI(url).path
      rescue URI::InvalidURIError
        "an unparseable URL"
      end
    end
  end
end
