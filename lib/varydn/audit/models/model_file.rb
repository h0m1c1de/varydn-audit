module Varydn
  module Audit
    class Models
      # One file's classes and modules, by visiting its syntax tree. Only calls
      # made directly in a class or module body count, as Rails' class macros
      # are written.
      class ModelFile
        attr_reader :declarations

        def initialize(path, source, problems)
          @path = path
          @declarations = []
          result = Prism.parse(source)
          problem = Schema.syntax_problem(result)
          problems << Schema::Problem.new(path:, message: problem) if problem
          visit(result.value, [])
        end

        private

        def visit(node, namespace)
          case node
          when Prism::ClassNode, Prism::ModuleNode then declare(node, namespace)
          else node.compact_child_nodes.each { |child| visit(child, namespace) }
          end
        end

        def declare(node, namespace)
          name = [ *namespace, declared_name(node.constant_path) ].join("::")
          statements = node.body&.body || []
          superclass = Syntax.constant_name(node.superclass) if node.is_a?(Prism::ClassNode)
          @declarations << Declaration.new(name:, superclass:, path: @path, **macros(statements))
          statements.each { |statement| visit(statement, name.split("::")) }
        end

        def macros(statements)
          {
            table_name: assigned(statements, :table_name=), abstract: assigned(statements, :abstract_class=) == true,
            database: database(statements), includes: includes(statements),
            encryptions: encryptions(statements + included_blocks(statements)).freeze
          }
        end

        # `class klass::Name` cannot be resolved, so it is taken by its last part.
        def declared_name(path) = Syntax.constant_name(path) || Syntax.last_part(path)

        def calls(statements, name)
          statements.select { |statement| statement in Prism::CallNode[receiver: nil, name: ^name] }
        end

        # self.table_name = "x" or self.abstract_class = true.
        def assigned(statements, name)
          call = statements.find { |statement| statement in Prism::CallNode[receiver: Prism::SelfNode, name: ^name] }
          value = arguments(call).first
          value.is_a?(Prism::TrueNode) || literal(value)
        end

        # connects_to database: { writing: :animals }
        def database(statements)
          options = keywords(calls(statements, :connects_to).first)
          literal(keywords_of(options["database"])["writing"])
        end

        # A concern declares its encryption inside `included do ... end`.
        def included_blocks(statements)
          calls(statements, :included).flat_map { |call| call.block&.body&.body || [] }
        end

        def encryptions(statements)
          ENCRYPTING.flat_map do |method, declaration|
            calls(statements, method).flat_map do |call|
              deterministic = keywords(call)["deterministic"].is_a?(Prism::TrueNode)
              arguments(call).filter_map { |node| literal(node) }
                             .map { |attribute| Encryption.new(attribute:, declaration:, deterministic:) }
            end
          end
        end

        def includes(statements)
          included = calls(statements, :include).flat_map { |call| arguments(call) }
          included.filter_map { |node| Syntax.constant_name(node) }
        end

        def arguments(call) = call&.arguments&.arguments || []

        def literal(node)
          node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
        end

        def keywords(call) = keywords_of(arguments(call).last)

        def keywords_of(node)
          return {} unless node.is_a?(Prism::KeywordHashNode) || node.is_a?(Prism::HashNode)

          node.elements.each_with_object({}) do |element, options|
            next unless element in Prism::AssocNode[key: Prism::SymbolNode => key]

            options[key.unescaped] = element.value
          end
        end
      end
    end
  end
end
