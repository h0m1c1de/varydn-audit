require "open3"

module Varydn
  module Audit
    module Github
      # Which GitHub repository a checkout is, from its origin remote. Only
      # github.com is recognised; anything else needs --github OWNER/NAME.
      module Remote
        SLUG = %r{\A[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/[A-Za-z0-9._-]{1,100}\z}
        URL_FORMS = [
          %r{\Agit@github\.com:(?<slug>[^/]+/[^/]+?)(?:\.git)?/?\z},
          %r{\A(?:https|ssh|git)://(?:[^@/]+@)?github\.com(?::\d+)?/(?<slug>[^/]+/[^/]+?)(?:\.git)?/?\z}
        ].freeze

        module_function

        def slug(root)
          url, _error, status = Open3.capture3("git", "-c", "core.fsmonitor=false", "-C", root.to_s,
                                               "remote", "get-url", "origin")
          parse(url.strip) if status.success?
        rescue Errno::ENOENT
          nil
        end

        def parse(url)
          URL_FORMS.each do |form|
            match = form.match(url)
            return match[:slug] if match && valid?(match[:slug])
          end
          nil
        end

        def valid?(slug)
          SLUG.match?(slug.to_s) && !slug.end_with?("/.", "/..")
        end
      end
    end
  end
end
