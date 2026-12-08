module Varydn
  module Audit
    # Every column whose name says it holds personal, health or payment data,
    # with the models that use its table and whether the value is encrypted.
    #
    # Protection is judged from the declaration and the column together,
    # because each library stores ciphertext differently:
    #
    # - Active Record encryption writes the attribute's own column.
    # - Lockbox writes `<attribute>_ciphertext`, from `has_encrypted`, or from
    #   `encrypts` in Lockbox before 1.0.
    # - attr_encrypted writes `encrypted_<attribute>`.
    #
    # A column shaped like ciphertext that no model declares is "unverified",
    # never "encrypted": the declaration may live somewhere this tool does not
    # read, or nowhere. A `_hash`, `_digest` or `_hmac` column is "hashed": it
    # holds a derivative of the value, which is still personal data but cannot
    # be read back. A table no model maps to is reported by its name.
    class SensitiveColumns
      # Columns that only exist to support encryption, never holding the value.
      AUXILIARY = /\A(?:encrypted_.+_(?:iv|salt)|.+_bidx)\z/
      STORAGE = [
        [ /\A(?<attribute>.+)_ciphertext\z/, "lockbox" ],
        [ /\Aencrypted_(?<attribute>.+)\z/, "attr_encrypted" ],
        [ /\A(?<attribute>.+)_(?:hash|digest|hmac)\z/, "hashed" ]
      ].freeze
      # Which declarations write which storage.
      WRITES = {
        "active_record" => %w[encrypts],
        "hashed" => [],
        "lockbox" => %w[lockbox encrypts],
        "attr_encrypted" => %w[attr_encrypted]
      }.freeze

      Column = Data.define(:database, :table, :column, :type, :category, :term, :label, :models, :protection,
                           :scheme, :deterministic) do
        def encrypted? = protection == "encrypted"

        def as_json
          {
            "database" => database, "table" => table, "column" => column, "type" => type, "category" => category,
            "term" => term, "label" => label, "models" => models.map(&:name), "protection" => protection,
            "scheme" => scheme, "deterministic" => deterministic
          }
        end
      end

      attr_reader :columns

      def initialize(schema, models, vocabulary: Vocabulary.default)
        @models = models
        @vocabulary = vocabulary
        @columns = schema.tables.flat_map { |table| classify(table) }.freeze
      end

      def by_model
        columns.flat_map { |column| column.models.map { |model| [ model, column ] } }
               .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
      end

      private

      def classify(table)
        models = @models.on_table(table.database, table.name)
        table.columns.filter_map { |column| sensitive(table, models, column) unless column.name.match?(AUXILIARY) }
      end

      def sensitive(table, models, column)
        attribute, storage = stored(column.name)
        match = @vocabulary.match(attribute)
        return unless match

        protection, scheme, deterministic = protection(models, attribute, storage)
        Column.new(database: table.database, table: table.name, column: column.name, type: column.type,
                   category: match.category, term: match.term, label: match.label, models:, protection:, scheme:,
                   deterministic:)
      end

      # The attribute a column holds, and the library its name says wrote it.
      def stored(name)
        STORAGE.each do |pattern, scheme|
          match = pattern.match(name)
          return [ match[:attribute], scheme ] if match
        end
        [ name, "active_record" ]
      end

      def protection(models, attribute, storage)
        encryption = models.filter_map { |model| model.encryption_of(attribute) }
                           .find { |candidate| WRITES.fetch(storage).include?(candidate.declaration) }
        return [ "encrypted", storage, encryption.deterministic ] if encryption
        return [ "hashed", nil, false ] if storage == "hashed"
        return [ "unverified", storage, false ] unless storage == "active_record"

        [ "plaintext", nil, false ]
      end
    end
  end
end
