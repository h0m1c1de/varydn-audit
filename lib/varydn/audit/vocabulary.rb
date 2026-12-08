require "yaml"

module Varydn
  module Audit
    # The column names that hold personal, health or payment data, from
    # data/vocabulary.yml. Matching is on whole tokens, never substrings.
    class Vocabulary
      PATH = File.expand_path("../../../data/vocabulary.yml", __dir__)
      POSITIONS = %w[any end].freeze

      Term = Data.define(:id, :category, :label, :names, :position) do
        # The number of tokens matched at the earliest place, or nil.
        def match(tokens)
          names.each do |name|
            offsets = position == "end" ? [ tokens.size - name.size ] : (0..(tokens.size - name.size)).to_a
            return name.size if offsets.any? { |offset| offset >= 0 && tokens[offset, name.size] == name }
          end
          nil
        end
      end

      Match = Data.define(:term, :category, :label)

      def self.default = @default ||= load(PATH)

      def self.load(path)
        new(YAML.safe_load_file(path, aliases: false))
      end

      # Splits camelCase and underscores into lower case tokens.
      def self.tokens(name)
        Inflector.underscore(name).split("_").reject(&:empty?)
      end

      attr_reader :version, :categories, :terms

      def initialize(document)
        @version = document.fetch("version")
        @categories = document.fetch("categories").freeze
        @fact_suffixes = document.fetch("fact_suffixes").freeze
        @terms = document.fetch("terms").map { |id, definition| term(id, definition) }.freeze
      end

      def match(name)
        tokens = self.class.tokens(name)
        @terms.each do |term|
          size = term.match(tokens)
          next unless size
          return nil if fact?(tokens, term, size)

          return Match.new(term: term.id, category: term.category, label: term.label)
        end
        nil
      end

      private

      # `email_verified_at` records that an email was verified, not the email.
      # Only a suffix outside the matched name counts, so `born_on` stays.
      def fact?(tokens, term, size)
        return false unless @fact_suffixes.include?(tokens.last)

        term.names.none? { |name| name.size == size && tokens.last(size) == name }
      end

      def term(id, definition)
        category = definition.fetch("category")
        position = definition.fetch("position", "any")
        raise Error, "vocabulary term #{id} has unknown category #{category}" unless @categories.key?(category)
        raise Error, "vocabulary term #{id} has unknown position #{position}" unless POSITIONS.include?(position)

        Term.new(id:, category:, label: definition.fetch("label"), position:,
                 names: definition.fetch("names").map { |name| name.to_s.split("_") }.freeze)
      end
    end
  end
end
