require "date"
require "time"

module Varydn
  module Audit
    module Github
      # Which merged pull requests to read: those merged on or after `since`,
      # newest first, at most `max_pulls` of them.
      class Window
        DEFAULT_DAYS = 90
        DEFAULT_MAX_PULLS = 200

        attr_reader :since, :max_pulls

        # `since` is a number of days back from now, an ISO 8601 date (from
        # its midnight UTC) or an ISO 8601 time.
        def self.parse(since: DEFAULT_DAYS, max_pulls: DEFAULT_MAX_PULLS, now: Time.now)
          new(since: start(since.to_s, now), max_pulls:)
        end

        def self.start(since, now)
          return now - (Integer(since, 10) * 86_400) if since.match?(/\A\d+\z/)
          return Time.iso8601(since) if since.include?("T")

          Time.utc(*Date.iso8601(since).then { |date| [ date.year, date.month, date.day ] })
        rescue ArgumentError # Date::Error is one
          raise Error, "--since takes a number of days or a YYYY-MM-DD date, got #{since}"
        end

        def initialize(since:, max_pulls:)
          unless max_pulls.is_a?(Integer) && max_pulls.positive?
            raise Error, "--max-prs must be a whole number of at least 1, got #{max_pulls}"
          end

          @since = since.utc
          @max_pulls = max_pulls
        end

        def cover?(timestamp)
          !timestamp.nil? && Time.iso8601(timestamp) >= since
        end
      end
    end
  end
end
