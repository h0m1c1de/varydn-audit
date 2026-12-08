module Varydn
  module Audit
    class AgentConfiguration
      # The `key: value` front matter Cursor rules and Copilot path instructions
      # carry. Deliberately not YAML: Cursor writes `globs: *.rb`, which YAML
      # reads as an alias and rejects, while Cursor itself accepts it. Parsing
      # as the tools do keeps valid files from being reported as broken.
      module FrontMatter
        DELIMITER = "---".freeze
        KEY = /\A[A-Za-z_][\w-]*\z/
        LIST_ITEM = /\A\s+-\s*(.*)\z/

        module_function

        def parse(text)
          lines = text.lines(chomp: true)
          return {} unless lines.first&.strip == DELIMITER

          closing = lines.drop(1).index { |line| line.strip == DELIMITER }
          raise ParseError.new("front matter opened on line 1 is never closed", line: 1) unless closing

          attributes(lines[1, closing])
        end

        def attributes(lines)
          current = nil

          lines.each_with_index.with_object({}) do |(line, offset), parsed|
            next if line.strip.empty? || line.lstrip.start_with?("#")

            if (item = line[LIST_ITEM, 1]) && current
              append(parsed, current, item)
            else
              current, value = pair(line, offset + 2)
              parsed[current] = value
            end
          end
        end

        def append(parsed, key, item)
          parsed[key] = Array(parsed[key]) << scalar(item)
        end

        def pair(line, number)
          key, separator, value = line.partition(":")
          key = key.strip
          raise ParseError.new("expected `key: value`", line: number) if separator.empty? || !key.match?(KEY)

          [ key, value.strip.empty? ? [] : scalar(value.strip) ]
        end

        def scalar(value)
          case value
          when "true" then true
          when "false" then false
          when /\A"(.*)"\z/, /\A'(.*)'\z/ then Regexp.last_match(1)
          else value
          end
        end
      end
    end
  end
end
