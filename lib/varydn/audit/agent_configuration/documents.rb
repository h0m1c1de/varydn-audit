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
          # json before 2.10, the default gem in Ruby 3.3 and 3.4, names no line.
          raise ParseError.new(AgentConfiguration.scrub(error.message), line: error.message[/line (\d+)/, 1]&.to_i)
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
