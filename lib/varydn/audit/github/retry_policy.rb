module Varydn
  module Audit
    module Github
      # Decides whether a response is worth asking for again, and how long to
      # wait first: GitHub's primary and secondary rate limits, and the
      # server errors a retry usually clears.
      class RetryPolicy
        MAX_ATTEMPTS = 4
        # A primary limit can take up to an hour to reset. Past this the run
        # stops and says when to resume; the cache keeps what was collected.
        MAX_WAIT_SECONDS = 300
        # GitHub's guidance when a secondary limit names no Retry-After.
        SECONDARY_WAIT_SECONDS = 60
        RETRIED_SERVER_ERRORS = [ 500, 502, 503, 504 ].freeze

        def initialize(clock:)
          @clock = clock
        end

        # Seconds to wait before trying again, or nil when the response stands.
        def wait(response, attempt)
          if [ 403, 429 ].include?(response.status)
            rate_limit_wait(response)
          elsif RETRIED_SERVER_ERRORS.include?(response.status) && attempt < MAX_ATTEMPTS - 1
            2**attempt
          end
        end

        private

        def rate_limit_wait(response)
          limits = response.rate_limit
          wait = requested_wait(limits, response)
          return unless wait

          spent_until!(limits) if wait > MAX_WAIT_SECONDS
          [ wait, 1 ].max
        end

        # A 403 with none of these is a permission refusal, not a limit.
        def requested_wait(limits, response)
          if limits["retry_after"]
            limits["retry_after"].to_i
          elsif limits["remaining"] == "0" && limits["reset"]
            limits["reset"].to_i - @clock.call.to_i + 1
          elsif response.github_message.to_s.match?(/secondary rate limit/i)
            SECONDARY_WAIT_SECONDS
          end
        end

        def spent_until!(limits)
          resume = limits["reset"] ? Time.at(limits["reset"].to_i).utc.strftime("%H:%M UTC") : "later"
          raise RateLimited, "GitHub's rate limit for this token is spent until #{resume}. " \
                             "Run again then: responses already collected are cached"
        end
      end
    end
  end
end
