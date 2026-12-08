module Varydn
  module Audit
    # Just enough of ActiveSupport's inflector to guess the table a model uses
    # when it does not say. A guess is only taken if the schema has that table,
    # so an irregular plural this does not know leaves the model unmapped
    # rather than mapped to the wrong table.
    module Inflector
      IRREGULAR = {
        "person" => "people", "man" => "men", "woman" => "women", "child" => "children", "mouse" => "mice",
        "ox" => "oxen", "foot" => "feet", "tooth" => "teeth", "goose" => "geese"
      }.freeze
      UNCOUNTABLE = %w[equipment information rice money species series fish sheep jeans police news metadata].freeze
      PLURALS = [
        [ /(quiz)\z/, '\1zes' ], [ /(matr|vert|ind)(?:ix|ex)\z/, '\1ices' ], [ /(x|ch|ss|sh)\z/, '\1es' ],
        [ /([^aeiouy]|qu)y\z/, '\1ies' ], [ /(?:([^f])fe|([lr])f)\z/, '\1\2ves' ], [ /sis\z/, "ses" ],
        [ /(octop|vir)us\z/, '\1i' ], [ /(alias|status|bus|campus)\z/, '\1es' ], [ /s\z/, "s" ], [ /\z/, "s" ]
      ].freeze

      module_function

      def underscore(name)
        name.to_s.gsub("::", "/").gsub(/([A-Z\d]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2')
            .tr("-", "_").downcase
      end

      # Pluralizes the last underscore separated word.
      def pluralize(word)
        *head, last = word.split("_", -1)
        [ *head, plural_word(last) ].join("_")
      end

      def plural_word(word)
        return word if word.empty? || UNCOUNTABLE.include?(word)
        return IRREGULAR[word] if IRREGULAR.key?(word)

        pattern, replacement = PLURALS.find { |rule, _replacement| word.match?(rule) }
        word.sub(pattern, replacement)
      end

      # The tables Rails would try for a model, most specific first: a class
      # nested in another model's namespace takes its prefix (post_comments),
      # one nested in a plain module does not (comments).
      def table_candidates(class_name)
        path = underscore(class_name).split("/")
        [ pluralize(path.join("_")), pluralize(path.last) ].uniq
      end
    end
  end
end
