require "json"

module Varydn
  module Audit
    # JSON laid out two spaces deep, the same on every Ruby. JSON.pretty_generate
    # writes an empty array as "[]" from json 2.10 and as "[\n\n]" before it,
    # and Ruby 3.3 ships 2.7, so the same report would differ byte for byte
    # between the operator's Ruby and the auditor's.
    module PrettyJson
      INDENT = "  ".freeze

      module_function

      def generate(value, depth = 0)
        case value
        when Hash then container("{", "}", value.map { |key, item| member(key, item, depth) }, depth)
        when Array then container("[", "]", value.map { |item| generate(item, depth + 1) }, depth)
        else JSON.generate(value)
        end
      end

      def member(key, item, depth)
        "#{JSON.generate(key.to_s)}: #{generate(item, depth + 1)}"
      end

      def container(open, close, members, depth)
        return "#{open}#{close}" if members.empty?

        inner = INDENT * (depth + 1)
        "#{open}\n#{members.map { |member| "#{inner}#{member}" }.join(",\n")}\n#{INDENT * depth}#{close}"
      end
    end
  end
end
