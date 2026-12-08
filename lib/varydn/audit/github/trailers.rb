module Varydn
  module Audit
    module Github
      # Git trailers (`Co-authored-by: ...`, `Signed-off-by: ...`) from a
      # commit message: the `Key: value` lines of its last paragraph, when
      # that paragraph is not the subject and every line in it is a trailer,
      # which is how `git interpret-trailers` reads them.
      module Trailers
        LINE = /\A(?<key>[A-Za-z][A-Za-z0-9-]*):[ \t]+(?<value>\S.*)\z/

        module_function

        def parse(message)
          paragraphs = message.to_s.gsub("\r\n", "\n").strip.split(/\n[ \t]*\n/)
          return [] if paragraphs.size < 2

          lines = paragraphs.last.lines.map(&:strip)
          matches = lines.map { |line| LINE.match(line) }
          return [] unless matches.all?

          matches.map { |match| { "key" => match[:key], "value" => match[:value].strip } }
        end
      end
    end
  end
end
