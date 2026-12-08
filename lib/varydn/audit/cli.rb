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
        Usage: varydn-audit assess PATH [--output DIR] [--notes FILE] [--fail-on LEVEL]
                                        [--github OWNER/NAME | --no-github]
               varydn-audit diff OLD.json NEW.json [--json] [--fail-on LEVEL]
               varydn-audit --version
               varydn-audit --help

        Commands:
            assess PATH    Assess the repository checked out at PATH
            diff OLD NEW   Compare two report.json files from assessments of one repository

        Run `varydn-audit assess --help` or `varydn-audit diff --help` for options.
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
        else run(command, arguments)
        end
      rescue OptionParser::ParseError, Error => error
        print_and_exit(@stderr, "varydn-audit: #{error.message}", EXIT_ERROR)
      rescue Interrupt
        EXIT_INTERRUPTED
      end

      private

      def run(command, arguments)
        return assess(arguments) if command == "assess"
        return Diff.new(stdout: @stdout, stderr: @stderr).call(arguments) if command == "diff"

        raise Error, "unknown command #{command}. Run varydn-audit --help"
      end

      def parse_global_flags(arguments)
        flag = nil
        OptionParser.new do |parser|
          parser.on("-v", "--version") { flag = :version }
          parser.on("-h", "--help") { flag = :help }
        end.order!(arguments)
        flag
      end

      def assess(arguments)
        settings = { fail_on: DEFAULT_FAIL_ON, output: nil, notes: nil, help: false, **GithubStep::DEFAULTS }
        parser = assess_parser(settings)
        paths = parser.parse(arguments)

        return print_and_exit(@stdout, parser.help, EXIT_CLEAN) if settings[:help]
        raise Error, "assess takes exactly one PATH, got #{paths.size}" unless paths.one?

        settings[:window] = Github::Window.parse(since: settings[:since], max_pulls: settings[:max_pulls])
        run_assessment(paths.first, settings)
      end

      def run_assessment(path, settings)
        step = GithubStep.new(settings, stdout: @stdout, stderr: @stderr, client: @github_client)
        github = step.collection(path)
        report = Assessment.new(path, checks: @checks, github:, notes: settings[:notes]).run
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
          options.on("--output DIR",
                     "Write report.json, report.md and report.html into DIR, creating it if needed") do |directory|
            settings[:output] = directory
          end
          options.on("--notes FILE", "Add the manual review notes in FILE, markdown, to the report") do |file|
            settings[:notes] = Notes.read(file)
          end
          GithubStep.define_options(options, settings)
          options.on("-h", "--help", "Show this help") { settings[:help] = true }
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
