module Varydn
  module Audit
    class CLI
      # `varydn-audit diff OLD.json NEW.json`: what a re-assessment changed.
      # Prints new, resolved and persisting findings, or the comparison as
      # JSON with --json. --fail-on judges only the new findings, so a
      # pipeline can refuse regressions while known findings are worked off.
      class Diff
        BUCKETS = { "New" => :added, "Resolved" => :resolved, "Persisting" => :persisting }.freeze

        def initialize(stdout:, stderr:)
          @stdout = stdout
          @stderr = stderr
        end

        def call(arguments)
          settings = { json: false, fail_on: nil, help: false }
          parser = option_parser(settings)
          paths = parser.parse(arguments)

          return print(parser.help, EXIT_CLEAN) if settings[:help]

          compare(paths, settings)
        end

        private

        def compare(paths, settings)
          raise Error, "diff takes OLD.json and NEW.json, got #{paths.size} paths" unless paths.size == 2

          diff = ReportDiff.read(*paths)
          warn_if_repositories_differ(diff)
          @stdout.puts(settings[:json] ? PrettyJson.generate(diff.as_json) : text(diff))
          fails?(diff, settings[:fail_on]) ? EXIT_FINDINGS : EXIT_CLEAN
        end

        def option_parser(settings)
          OptionParser.new do |options|
            options.banner = "Usage: varydn-audit diff OLD.json NEW.json [options]"
            options.on("--json", "Print the comparison as JSON") { settings[:json] = true }
            options.on("--fail-on LEVEL", Severity::LEVELS,
                       "Exit 1 when any new finding is at or above LEVEL (#{Severity::LEVELS.join(", ")})") do |level|
              settings[:fail_on] = level
            end
            options.on("-h", "--help", "Show this help") { settings[:help] = true }
          end
        end

        def warn_if_repositories_differ(diff)
          return if diff.same_repository?

          @stderr.puts "varydn-audit: warning: the reports assess different repositories " \
                       "(#{diff.old.root} and #{diff.new.root}), so findings may not correspond"
        end

        def fails?(diff, threshold)
          threshold && diff.added.any? { |finding| Severity.at_least?(finding["severity"], threshold) }
        end

        def text(diff)
          lines = [ "#{side(diff.old)} to #{side(diff.new)}",
                    "#{diff.added.size} new, #{diff.resolved.size} resolved, #{diff.persisting.size} persisting" ]
          BUCKETS.each { |heading, bucket| lines.push("", "#{heading}:", *finding_lines(diff.public_send(bucket))) }
          lines.join("\n")
        end

        def side(report)
          "#{report.path} (#{report.generated_at})"
        end

        def finding_lines(findings)
          return [ "  none" ] if findings.empty?

          findings.map do |finding|
            location = [ finding["file"], finding["line"] ].compact.join(":")
            "  #{finding["severity"].ljust(8)} #{finding["rule_id"]}  #{location}  #{finding["title"]}"
          end
        end

        def print(message, status)
          @stdout.puts message
          status
        end
      end
    end
  end
end
