require "json"

module Varydn
  module Audit
    module Github
      # The parts of a response the collector uses. Nothing else is kept, so
      # the cache holds no request or response headers that could carry a
      # credential. `rate_limit` holds GitHub's limit headers by name.
      Response = Data.define(:status, :body, :next_url, :accepted_permissions, :rate_limit) do
        def self.from_http(http_response)
          new(status: http_response.code.to_i, body: utf8(http_response.body),
              next_url: next_link(http_response["link"]),
              accepted_permissions: http_response["x-accepted-github-permissions"],
              rate_limit: {
                "remaining" => http_response["x-ratelimit-remaining"],
                "reset" => http_response["x-ratelimit-reset"],
                "retry_after" => http_response["retry-after"]
              }.compact)
        end

        # Net::HTTP hands the body over as bytes. GitHub sends UTF-8, and the
        # cache cannot write JSON from bytes, so it is labelled as such here.
        def self.utf8(body)
          body.to_s.dup.force_encoding(Encoding::UTF_8).scrub
        end

        def self.next_link(header)
          header.to_s.split(",").each do |part|
            target, *parameters = part.split(";").map(&:strip)
            return target.delete_prefix("<").delete_suffix(">") if parameters.include?('rel="next"')
          end
          nil
        end

        def self.from_json(text)
          new(**JSON.parse(text).transform_keys(&:to_sym))
        end

        def success?
          (200..299).cover?(status)
        end

        def json
          body.to_s.empty? ? nil : JSON.parse(body)
        end

        def github_message
          parsed = json
          parsed["message"] if parsed.is_a?(Hash)
        rescue JSON::ParserError
          nil
        end

        def to_json(*)
          JSON.generate(to_h)
        end
      end
    end
  end
end
