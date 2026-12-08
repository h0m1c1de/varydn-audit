require "fileutils"

module Varydn
  module Audit
    # Writes report files into an output directory. Each file is written to a
    # temporary name and renamed, so an interrupted run never leaves a
    # truncated report that looks complete.
    class ReportWriter
      # Redacted, but still a map of where a customer's weaknesses are. The
      # operator decides who reads it.
      FILE_MODE = 0o600

      def initialize(directory)
        @directory = Pathname(directory).expand_path
      end

      def write(report)
        FileUtils.mkdir_p(@directory)
        raise Error, "#{@directory} is not a directory" unless @directory.directory?

        [
          write_file("report.json", report.to_json), write_file("report.md", MarkdownReport.new(report).render),
          write_file("report.html", HtmlReport.new(report).render)
        ]
      rescue SystemCallError => error
        raise Error, "could not write the report to #{@directory}: #{error.message}"
      end

      private

      def write_file(name, contents)
        destination = @directory.join(name)
        staging = @directory.join(".#{name}.#{Process.pid}.tmp")

        File.open(staging, File::WRONLY | File::CREAT | File::TRUNC, FILE_MODE) { |file| file.write(contents) }
        File.chmod(FILE_MODE, staging)
        File.rename(staging, destination)
        destination
      ensure
        FileUtils.rm_f(staging) if staging
      end
    end
  end
end
