module Varydn
  module Audit
    # Closed vocabulary, identical to the console's ScanReport::SEVERITIES. A
    # level the console has never seen makes it refuse the whole report.
    module Severity
      LEVELS = %w[low medium high critical].freeze

      def self.valid?(level)
        LEVELS.include?(level.to_s)
      end

      def self.at_least?(level, threshold)
        rank(level) >= rank(threshold)
      end

      def self.rank(level)
        LEVELS.index(level.to_s) or raise ArgumentError, "unknown severity: #{level.inspect}"
      end
    end
  end
end
