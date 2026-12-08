require "net/http"
require "uri"

module Varydn
  module Audit
    module Github
      # GET requests to the GitHub REST API over one kept-alive connection.
      #
      # The host is checked before anything is sent, for the first URL and for
      # every pagination link and redirect after it, so "nothing is uploaded"
      # holds whatever GitHub or a proxy answers. Every error leaving the
      # client has had the token scrubbed from its message and drops the
      # exception it came from, whose message could still hold it.
      class Client
        BASE = URI("https://#{HOST}/").freeze
        API_VERSION = "2022-11-28".freeze
        PER_PAGE = 100

        MAX_REDIRECTS = 3

        attr_reader :requests

        def initialize(credential:, cache: nil, per_page: PER_PAGE, sleeper: ->(seconds) { sleep(seconds) },
                       clock: -> { Time.now })
          @credential = credential
          @per_page = per_page
          @cache = cache
          @sleeper = sleeper
          @retry_policy = RetryPolicy.new(clock:)
          @requests = 0
        end

        # The parsed body of a successful response. Anything else raises
        # HTTPError, which the caller may read for the status and message.
        def get(path, query = {})
          response = fetch(url_for(path, query))
          raise http_error(response, path) unless response.success?

          response.json
        end

        # Every item of a list endpoint, following Link rel="next". Lazy, so a
        # caller that stops early (a date window, --max-prs) fetches no further
        # pages.
        def paginate(path, query = {})
          first = url_for(path, { per_page: @per_page }.merge(query))

          Enumerator.new do |items|
            url = first
            while url
              response = fetch(url)
              raise http_error(response, path) unless response.success?

              Array(response.json).each { |item| items << item }
              url = response.next_url
            end
          end.lazy
        end

        def close
          @connection&.finish if @connection&.started?
        rescue IOError
          nil
        ensure
          @connection = nil
        end

        private

        def url_for(path, query)
          uri = URI.join(BASE, path.delete_prefix("/"))
          uri.query = URI.encode_www_form(query.sort.to_h) unless query.empty?
          uri.to_s
        end

        def fetch(url)
          return request_with_retries(url) unless @cache

          @cache.fetch(url) { request_with_retries(url) }
        end

        def request_with_retries(url)
          RetryPolicy::MAX_ATTEMPTS.times do |attempt|
            response = follow(url)
            wait = @retry_policy.wait(response, attempt)
            return response unless wait

            @sleeper.call(wait)
          end
          raise RateLimited, "GitHub refused #{Github.path_of(url)} #{RetryPolicy::MAX_ATTEMPTS} times. Try again later"
        end

        def follow(url)
          MAX_REDIRECTS.succ.times do
            response, location = perform(url)
            return response unless location

            url = URI.join(url, location).to_s
          end
          raise Error, "GitHub redirected #{Github.path_of(url)} more than #{MAX_REDIRECTS} times"
        end

        # Returns the response, or the redirect target in its place.
        def perform(url)
          uri = Github.api_uri(url)
          @requests += 1
          http_response = connection.request(build_request(uri))
          return [ nil, http_response["location"] ] if http_response.is_a?(Net::HTTPRedirection)

          [ Response.from_http(http_response), nil ]
        rescue Error
          raise
        rescue StandardError => error
          close
          message = "GitHub request to #{Github.path_of(url)} failed: #{error.class}: #{error.message}"
          raise Error, @credential.scrub(message), cause: nil
        end

        def connection
          @connection ||= Net::HTTP.new(HOST, 443).tap do |http|
            http.use_ssl = true
            http.open_timeout = 10
            http.read_timeout = 30
            http.start
          end
        end

        def build_request(uri)
          Net::HTTP::Get.new(uri).tap do |request|
            request["Authorization"] = @credential.authorization
            request["Accept"] = "application/vnd.github+json"
            request["X-GitHub-Api-Version"] = API_VERSION
            request["User-Agent"] = "varydn-audit/#{VERSION}"
          end
        end

        def http_error(response, path)
          message = response.github_message && @credential.scrub(response.github_message)
          HTTPError.new(status: response.status, path:, github_message: message,
                        accepted_permissions: response.accepted_permissions)
        end
      end
    end
  end
end
