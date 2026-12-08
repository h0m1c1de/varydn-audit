require "strscan"

module Varydn
  module Audit
    class Schema
      # Splits a SQL dump into statements of tokens. Strings, quoted
      # identifiers, comments and Postgres dollar quoting are recognised, so a
      # semicolon inside a function body or a default value does not end a
      # statement. Unterminated quotes run to the end of the file rather than
      # raising: a dump that is cut short still yields what precedes the cut.
      module SqlTokens
        Token = Data.define(:kind, :text) do
          def word?(*words) = kind == :word && words.include?(text.upcase)
          def punctuation?(character) = kind == :punctuation && text == character
          def identifier? = %i[word quoted].include?(kind)
        end

        SKIPPED = %r{\s+|--[^\n]*|/\*.*?(?:\*/|\z)}m
        STRING = /[eE]'(?:[^'\\]|\\.|'')*(?:'|\z)|'(?:[^']|'')*(?:'|\z)/m
        QUOTED = /"(?:[^"]|"")*(?:"|\z)|`(?:[^`]|``)*(?:`|\z)/m
        DOLLAR_TAG = /\$(?:[A-Za-z_][A-Za-z0-9_]*)?\$/
        WORD = /[A-Za-z_][A-Za-z0-9_$]*/
        NUMBER = /\d+(?:\.\d+)?/

        module_function

        def statements(source)
          tokens(source).slice_after { |token| token.punctuation?(";") }
                        .map { |statement| statement.reject { |token| token.punctuation?(";") } }
                        .reject(&:empty?)
        end

        # Whether the statement begins with these words, in order.
        def starts?(tokens, *words)
          words.each_with_index.all? { |word, index| tokens[index]&.word?(word) }
        end

        # The tokens after these leading words, or all of them if absent.
        def skip(tokens, *words) = starts?(tokens, *words) ? tokens.drop(words.size) : tokens

        # The tokens between an opening parenthesis and its match.
        def inside_parentheses(tokens)
          depth = 0
          tokens.take_while do |token|
            depth += 1 if token.punctuation?("(")
            depth -= 1 if token.punctuation?(")")
            depth.positive?
          end.drop(1)
        end

        # Split on commas outside parentheses.
        def split(tokens)
          depth = 0
          tokens.each_with_object([ [] ]) do |token, parts|
            depth += 1 if token.punctuation?("(")
            depth -= 1 if token.punctuation?(")")
            depth.zero? && token.punctuation?(",") ? parts << [] : parts.last << token
          end
        end

        # Whether the first token is this punctuation.
        def at?(tokens, character) = tokens.first&.punctuation?(character) || false

        def render(tokens)
          return if tokens.empty?

          tokens.map(&:text).join(" ").gsub(/\s*\(\s*/, "(").gsub(/\s*\)/, ")").gsub(/\s*,\s*/, ",")
        end

        def tokens(source)
          scanner = StringScanner.new(source.scrub)
          tokens = []
          tokens << next_token(scanner) until scanner.eos?
          tokens.compact
        end

        def next_token(scanner)
          if scanner.skip(SKIPPED) then nil
          elsif (text = scanner.scan(STRING)) then Token.new(kind: :string, text:)
          elsif (text = scanner.scan(QUOTED)) then Token.new(kind: :quoted, text: unquote(text))
          elsif (tag = scanner.scan(DOLLAR_TAG)) then dollar_quoted(scanner, tag)
          elsif (text = scanner.scan(WORD)) then Token.new(kind: :word, text:)
          elsif (text = scanner.scan(NUMBER)) then Token.new(kind: :number, text:)
          else Token.new(kind: :punctuation, text: scanner.getch)
          end
        end

        def dollar_quoted(scanner, tag)
          body = scanner.scan_until(/#{Regexp.escape(tag)}/) || scanner.rest.tap { scanner.terminate }
          Token.new(kind: :string, text: "#{tag}#{body}")
        end

        def unquote(text)
          quote = text[0]
          body = text[1..]
          body = body.delete_suffix(quote)
          body.gsub(quote * 2, quote)
        end
      end
    end
  end
end
