require "erb"

module Varydn
  module Audit
    # report.html: one self-contained page for the buyer and the auditor. The
    # same content as report.md, from the same ReportView, laid out for the
    # screen and for print. No script, no external request: every style is
    # inline and every piece of repository or GitHub text is escaped.
    class HtmlReport
      TEMPLATE_PATH = File.expand_path("../../../data/report.html.erb", __dir__)
      STYLESHEET_PATH = File.expand_path("../../../data/report.css", __dir__)
      SEVERITY_ORDER = Severity::LEVELS.reverse.freeze

      include MarkdownReport::Copy

      def self.template
        @template ||= ERB.new(File.read(TEMPLATE_PATH, encoding: Encoding::UTF_8), trim_mode: "-")
      end

      def self.stylesheet
        @stylesheet ||= File.read(STYLESHEET_PATH, encoding: Encoding::UTF_8)
      end

      def initialize(report)
        @report = report
        @view = ReportView.new(report)
      end

      def render
        self.class.template.result(binding)
      end

      private

      attr_reader :report, :view

      def escape(text)
        ERB::Util.html_escape(text.to_s)
      end

      def code(text)
        "<code>#{escape(text)}</code>"
      end

      # Our own prose marks code with backticks, as the markdown report does.
      # It is escaped first, so only the spans become markup.
      def prose(text)
        escape(text).gsub(/`([^`]+)`/) { "<code>#{Regexp.last_match(1)}</code>" }
      end

      def location(finding)
        finding.line ? "#{finding.file}:#{finding.line}" : finding.file
      end

      def severity_changes?(index)
        index.zero? || report.findings[index - 1].severity != report.findings[index].severity
      end

      def stylesheet
        self.class.stylesheet
      end
    end
  end
end
