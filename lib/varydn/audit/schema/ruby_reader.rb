require "prism"

module Varydn
  module Audit
    class Schema
      # Reads db/schema.rb from its syntax tree. Only the shapes Rails' dumper
      # writes are understood: create_table with a block of column calls on its
      # block parameter, and add_column. The file is parsed, never evaluated, so
      # whatever else a hand edited schema.rb contains never runs.
      class RubyReader
        # Calls on the table that declare something other than a column.
        NOT_COLUMNS = %i[
          index check_constraint foreign_key exclusion_constraint unique_constraint remove remove_index
          remove_references remove_belongs_to remove_timestamps
        ].freeze
        REFERENCES = %i[references belongs_to].freeze
        # Calls whose columns do not depend on their arguments.
        TIMESTAMPS = %w[created_at updated_at].map { |name| Column.new(name:, type: "datetime") }.freeze
        FIXED = NOT_COLUMNS.to_h { |name| [ name, [].freeze ] }.merge(timestamps: TIMESTAMPS).freeze

        attr_reader :tables, :problems

        def initialize(source)
          result = Prism.parse(source)
          @tables = {}
          @problems = result.errors.map { |error| "line #{error.location.start_line}: #{error.message}" }
          visit(result.value)
        end

        private

        def visit(node)
          case node
          in Prism::CallNode[receiver: nil, name: :create_table] then create_table(node)
          in Prism::CallNode[receiver: nil, name: :add_column] then add_column(node)
          else node.compact_child_nodes.each { |child| visit(child) }
          end
        end

        def create_table(node)
          arguments = arguments_of(node)
          table = literal(arguments.first)
          return unless table

          @tables[qualified(table)] ||= []
          (primary_key(options(arguments)) + block_columns(node.block)).each { |column| add(table, column) }
        end

        def block_columns(block)
          column_calls(block).flat_map { |call| FIXED.fetch(call.name) { columns_of(call) } }
        end

        def add_column(node)
          table, name, type = arguments_of(node).map { |argument| literal(argument) }
          add(table, Column.new(name:, type:)) if table && name
        end

        # Rails adds an id column unless told otherwise. A composite key names
        # columns the block declares itself.
        def primary_key(options)
          return [] if options[:id].is_a?(Prism::FalseNode) || options[:primary_key].is_a?(Prism::ArrayNode)

          [ Column.new(name: literal(options[:primary_key]) || "id", type: literal(options[:id]) || "primary_key") ]
        end

        def column_calls(block)
          return [] unless block in Prism::BlockNode[
            parameters: Prism::BlockParametersNode[
              parameters: Prism::ParametersNode[ requireds: [ Prism::RequiredParameterNode => parameter, * ] ]
            ]
          ]

          (block.body&.body || []).select do |statement|
            statement in Prism::CallNode[receiver: Prism::LocalVariableReadNode[name: ^(parameter.name)]]
          end
        end

        def columns_of(call)
          arguments = arguments_of(call)
          names = arguments.filter_map { |argument| literal(argument) }

          case call.name
          when *REFERENCES then references(names, options(arguments))
          when :column then names.first(1).map { |name| Column.new(name:, type: names[1]) }
          else names.map { |name| Column.new(name:, type: call.name.to_s) }
          end
        end

        def references(names, options)
          type = literal(options[:type]) || "bigint"
          polymorphic = options[:polymorphic].is_a?(Prism::TrueNode)

          names.flat_map do |name|
            [ Column.new(name: "#{name}_id", type:), (Column.new(name: "#{name}_type", type: "string") if polymorphic) ]
              .compact
          end
        end

        def options(arguments)
          hash = arguments.last
          return {} unless hash.is_a?(Prism::KeywordHashNode)

          hash.elements.each_with_object({}) do |element, options|
            key = literal(element.key) if element.is_a?(Prism::AssocNode)
            options[key.to_sym] = element.value if key
          end
        end

        def arguments_of(call) = call.arguments&.arguments || []

        def literal(node)
          node.unescaped if node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)
        end

        def qualified(name) = Schema.table_name(name.split("."))

        def add(table, column)
          columns = (@tables[qualified(table)] ||= [])
          columns << column unless columns.any? { |existing| existing.name == column.name }
        end
      end
    end
  end
end
