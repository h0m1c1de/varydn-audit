module Varydn
  module Audit
    class MarkdownReport
      # Markdown building blocks. Text from the repository or GitHub goes
      # through `code`, never straight into the document.
      module Formatting
        private

        # A code span fenced with one more backtick than the longest run
        # inside it, padded when the text starts or ends with a backtick.
        def code(text)
          text = text.to_s.gsub(/\s*\n\s*/, " ").strip
          fence = "`" * (text.scan(/`+/).map(&:length).max.to_i + 1)
          padding = text.start_with?("`") || text.end_with?("`") ? " " : ""
          "#{fence}#{padding}#{text}#{padding}#{fence}"
        end

        # GitHub tables split on a pipe even inside a code span.
        def cell(text)
          text.gsub("|", "\\|")
        end

        def table(headings, rows)
          lines = [ headings, Array.new(headings.size, "---"), *rows ]
          lines.map { |cells| "| #{cells.join(" | ")} |" }.join("\n")
        end

        def count(number, noun)
          "#{number} #{noun}#{"s" unless number == 1}"
        end
      end
    end
  end
end
