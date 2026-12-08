require "json"
require "yaml"

module Varydn
  module Audit
    class AgentConfiguration
      # Strict JSON and YAML loading for agent configuration. Every parser
      # failure becomes a ParseError whose message has been scrubbed, since
      # JSON and YAML errors quote the text they choked on.
      module Documents
        BYTE_ORDER_MARK = "\uFEFF".freeze

        module_function

        def json_object(text)
          parsed = JSON.parse(text.delete_prefix(BYTE_ORDER_MARK))
          raise ParseError, "expected a JSON object at the top level" unless parsed.is_a?(Hash)

          parsed
        rescue JSON::ParserError => error
          raise ParseError.new(AgentConfiguration.scrub(error.message), line: json_error_line(error.message, text))
        end

        # The line a JSON error is on, only where the token the parser quotes
        # is found there. json before 2.10 (Ruby 3.3 and 3.4) names no line,
        # and 2.18.3 (Ruby 4.0) names the line before the error.
        def json_error_line(message, text)
          token, line, column = message.match(/got: '(.*)' at line (\d+) column (\d+)\z/m)&.captures
          return unless token

          lines = text.lines
          [ line.to_i, line.to_i + 1 ].find do |candidate|
            lines[candidate - 1]&.[]((column.to_i - 1)..)&.start_with?(token.delete_suffix("..."))
          end
        end

        def yaml_mapping(text)
          document = YAML.safe_load(text, aliases: false)
          raise ParseError, "expected a mapping at the top level" unless document.nil? || document.is_a?(Hash)

          document
        rescue Psych::SyntaxError => error
          raise ParseError.new(AgentConfiguration.scrub("#{error.problem} #{error.context}".strip), line: error.line)
        rescue Psych::Exception => error
          raise ParseError, AgentConfiguration.scrub(error.message)
        end
      end
    end
  end
end
