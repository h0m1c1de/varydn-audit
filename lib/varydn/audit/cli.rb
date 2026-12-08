require "optparse"

module Varydn
  module Audit
    class CLI
      EXIT_CLEAN = 0
      EXIT_FINDINGS = 1
      EXIT_ERROR = 2
      EXIT_INTERRUPTED = 130

      DEFAULT_FAIL_ON = "high".freeze

      USAGE = <<~USAGE.freeze
        Usage: varydn-audit assess PATH [--output DIR] [--fail-on LEVEL] [--github OWNER/NAME | --no-github]
               varydn-audit --version
               varydn-audit --help

        Commands:
            assess PATH    Assess the repository checked out at PATH

        Run `varydn-audit assess --help` for assess options.
      USAGE

      def initialize(argv, stdout: $stdout, stderr: $stderr, checks: Audit.checks, github_client: nil)
        @argv = argv
        @stdout = stdout
        @stderr = stderr
        @checks = checks
        @github_client = github_client
      end

      def call
        arguments = @argv.dup
        command = parse_global_flags(arguments) || arguments.shift

        case command
        when :version then print_and_exit(@stdout, "varydn-audit #{VERSION}", EXIT_CLEAN)
        when :help then print_and_exit(@stdout, USAGE, EXIT_CLEAN)
        when nil then print_and_exit(@stderr, USAGE, EXIT_ERROR)
        when "assess" then assess(arguments)
        else raise Error, "unknown command #{command}. Run varydn-audit --help"
        end
      rescue OptionParser::ParseError, Error => error
        print_and_exit(@stderr, "varydn-audit: #{error.message}", EXIT_ERROR)
      rescue Interrupt
        EXIT_INTERRUPTED
      end

      private

      def parse_global_flags(arguments)
        flag = nil
        OptionParser.new do |parser|
          parser.on("-v", "--version") { flag = :version }
          parser.on("-h", "--help") { flag = :help }
        end.order!(arguments)
        flag
      end

      def assess(arguments)
        settings = { fail_on: DEFAULT_FAIL_ON, output: nil, help: false, github: true, slug: nil, refresh: false }
        parser = assess_parser(settings)
        paths = parser.parse(arguments)

        return print_and_exit(@stdout, parser.help, EXIT_CLEAN) if settings[:help]
        raise Error, "assess takes exactly one PATH, got #{paths.size}" unless paths.one?

        run_assessment(paths.first, settings)
      end

      def run_assessment(path, settings)
        step = GithubStep.new(settings, stdout: @stdout, stderr: @stderr, client: @github_client)
        github = step.collection(path)
        report = Assessment.new(path, checks: @checks, github:).run
        @stdout.puts summary(report, path)
        step.report(report.github)
        write_report(report, settings[:output]) if settings[:output]
        report.fails?(settings[:fail_on]) ? EXIT_FINDINGS : EXIT_CLEAN
      ensure
        github&.close
      end

      def assess_parser(settings)
        OptionParser.new do |options|
          options.banner = "Usage: varydn-audit assess PATH [options]"
          options.on("--fail-on LEVEL", Severity::LEVELS,
                     "Exit 1 when any finding is at or above LEVEL (#{Severity::LEVELS.join(", ")}). " \
                     "Default: #{DEFAULT_FAIL_ON}") { |level| settings[:fail_on] = level }
          options.on("--output DIR", "Write report.json and report.md into DIR, creating it if needed") do |directory|
            settings[:output] = directory
          end
          github_options(options, settings)
          options.on("-h", "--help", "Show this help") { settings[:help] = true }
        end
      end

      def github_options(options, settings)
        options.on("--github OWNER/NAME", "Read branch protection of OWNER/NAME. Default: the origin remote") do |slug|
          raise OptionParser::InvalidArgument, "--github #{slug} is not OWNER/NAME" unless Github::Remote.valid?(slug)

          settings[:slug] = slug
        end
        options.on("--no-github", "Assess the checkout only, without reading GitHub") { settings[:github] = false }
        options.on("--refresh", "Ask GitHub again rather than reading responses cached in the output directory") do
          settings[:refresh] = true
        end
      end

      def summary(report, path)
        noun = report.findings.one? ? "finding" : "findings"
        "#{report.findings.size} #{noun} in #{Pathname(path).expand_path}"
      end

      def write_report(report, directory)
        ReportWriter.new(directory).write(report).each { |written| @stdout.puts "Wrote #{written}" }
      end

      def print_and_exit(stream, message, status)
        stream.puts message
        status
      end
    end
  end
end
