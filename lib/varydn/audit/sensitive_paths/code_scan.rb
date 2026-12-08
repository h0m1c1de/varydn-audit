module Varydn
  module Audit
    class SensitivePaths
      # Finds the constants and calls the rules name in Ruby source, by its
      # syntax tree, so a name in a comment or a string is not evidence.
      class CodeScan
        Evidence = Data.define(:path, :line, :rule, :text) do
          def reason = "#{text} (line #{line})"
        end

        def initialize(rules)
          @constants = rules.flat_map { |rule| rule.constants.map { |name| [ name, rule ] } }
          @calls = calls_of(rules)
          # A file naming none of these is not parsed at all.
          @needle = Regexp.union(needles)
        end

        # The first place in the file each rule's name appears.
        def evidence(path, source)
          return [] unless @needle.match?(source)

          found = {}
          walk(Prism.parse(source).value) do |node|
            matches(node).each do |rule, text|
              found[[ rule, text ]] ||= Evidence.new(path:, line: node.location.start_line, rule:, text:)
            end
          end
          found.values
        end

        private

        # Call name to every rule naming it: pundit and action_policy share some.
        def calls_of(rules)
          pairs = rules.flat_map { |rule| rule.calls.map { |name| [ name, rule ] } }
          pairs.group_by(&:first).transform_values { |group| group.map(&:last) }
        end

        def needles
          constants = @constants.map { |name, _rule| name.split("::").first }
          calls = @calls.keys.map { |key| key.split(".").last }
          (constants + calls).uniq
        end

        # In source order. A constant path is matched whole, not by its parts.
        def walk(tree)
          stack = [ tree ]
          while (node = stack.pop)
            yield node
            stack.concat(node.compact_child_nodes.reverse) unless node.is_a?(Prism::ConstantPathNode)
          end
        end

        def matches(node)
          case node
          when Prism::CallNode then call_matches(node)
          when Prism::ConstantReadNode, Prism::ConstantPathNode then constant_matches(Syntax.constant_name(node))
          else []
          end
        end

        def call_matches(node)
          keys = [ node.name.to_s ]
          keys << "#{node.receiver.name}.#{node.name}" if node.receiver.is_a?(Prism::CallNode)
          keys.flat_map { |key| @calls.fetch(key, []).map { |rule| [ rule, "calls #{key}" ] } }
        end

        def constant_matches(name)
          return [] unless name

          @constants.filter_map do |constant, rule|
            [ rule, "references #{name}" ] if name == constant || name.start_with?("#{constant}::")
          end
        end
      end
    end
  end
end
