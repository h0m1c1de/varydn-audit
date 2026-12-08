module Varydn
  module Audit
    class Schema
      # Reads db/structure.sql: CREATE TABLE column lists and ALTER TABLE ...
      # ADD COLUMN, in the dialects Rails dumps (Postgres, MySQL and SQLite).
      # Unquoted identifiers are folded to lower case as Postgres folds them;
      # quoted ones are kept exactly.
      class SqlReader
        include SqlTokens

        # Reserved words that open a table constraint rather than a column, so a
        # column with one of these names is always quoted.
        TABLE_CONSTRAINTS = %w[CONSTRAINT PRIMARY UNIQUE CHECK FOREIGN EXCLUDE LIKE].freeze
        # MySQL's index clauses. These words are not reserved in Postgres, where
        # `key` is an ordinary column name, so they open an index only in the
        # shape mysqldump writes: followed by a quoted name or a parenthesis.
        INDEX_CLAUSES = %w[KEY INDEX FULLTEXT SPATIAL].freeze
        # Words that end a column's type and begin its constraints.
        COLUMN_CONSTRAINTS = %w[
          DEFAULT NOT NULL CONSTRAINT PRIMARY REFERENCES CHECK UNIQUE GENERATED COLLATE AUTO_INCREMENT COMMENT
          IDENTITY
        ].freeze
        TABLE_MODIFIERS = %w[GLOBAL LOCAL TEMP TEMPORARY UNLOGGED].freeze

        attr_reader :tables

        def initialize(source)
          @tables = {}
          SqlTokens.statements(source).each { |statement| read(statement) }
        end

        # Nothing is reported as unreadable: a statement this reader does not
        # recognise is simply not a table.
        def problems = []

        private

        def read(tokens)
          if starts?(tokens, "CREATE")
            create_table(skip(tokens.drop(1), "OR", "REPLACE").drop_while { |token| token.word?(*TABLE_MODIFIERS) })
          elsif starts?(tokens, "ALTER") then alter_table(tokens.drop(1))
          end
        end

        def create_table(tokens)
          return unless starts?(tokens, "TABLE")

          name, rest = qualified_name(skip(tokens.drop(1), "IF", "NOT", "EXISTS"))
          return unless name && at?(rest, "(")

          @tables[name] ||= []
          split(inside_parentheses(rest)).each { |definition| add(name, column(definition)) }
        end

        def alter_table(tokens)
          return unless starts?(tokens, "TABLE")

          name, rest = qualified_name(skip(skip(tokens.drop(1), "IF", "EXISTS"), "ONLY"))
          return unless name

          rest = rest.drop(1) if at?(rest, "*")
          split(rest).each { |action| add(name, added_column(action)) }
        end

        def added_column(action)
          return unless starts?(action, "ADD")

          action = action.drop(1)
          column(skip(skip(action, "COLUMN"), "IF", "NOT", "EXISTS")) unless constraint?(action)
        end

        def column(definition)
          return if constraint?(definition) || !definition.first.identifier?

          Column.new(name: identifier(definition.first), type: render(type_of(definition.drop(1))))
        end

        # Up to the first constraint. A MySQL CHARACTER SET follows the type
        # rather than being part of it.
        def type_of(tokens)
          tokens.take_while.with_index do |token, index|
            !token.word?(*COLUMN_CONSTRAINTS) && !(token.word?("CHARACTER") && tokens[index + 1]&.word?("SET"))
          end
        end

        def constraint?(definition)
          first, following = definition
          return true if first.nil? || first.word?(*TABLE_CONSTRAINTS)

          return false unless first.word?(*INDEX_CLAUSES)

          following.nil? || following.kind == :quoted || following.punctuation?("(") || following.word?(*INDEX_CLAUSES)
        end

        # A dotted name, then whatever follows it.
        def qualified_name(tokens)
          parts = []
          while tokens.first&.identifier?
            parts << identifier(tokens.first)
            tokens = tokens.drop(1)
            break unless tokens.first&.punctuation?(".")

            tokens = tokens.drop(1)
          end
          [ (Schema.table_name(parts) if parts.any?), tokens ]
        end

        def identifier(token) = token.kind == :quoted ? token.text : token.text.downcase

        def add(table, column)
          return unless column

          columns = (@tables[table] ||= [])
          columns << column unless columns.any? { |existing| existing.name == column.name }
        end
      end
    end
  end
end
