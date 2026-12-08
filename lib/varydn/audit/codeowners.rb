module Varydn
  module Audit
    # The CODEOWNERS file GitHub would use, read as GitHub reads it: the last
    # matching rule wins, and a rule with no owners leaves its paths unowned.
    # Patterns follow gitignore. One with a slash before its end is anchored
    # at the root, one without matches at any depth, a trailing slash means
    # a directory, and a pattern naming a directory covers what is under it.
    class Codeowners
      MATCH_FLAGS = File::FNM_PATHNAME | File::FNM_DOTMATCH

      Rule = Data.define(:pattern, :owners, :line)

      attr_reader :path, :rules

      def self.from(agent_configuration)
        entry = agent_configuration.entries.find do |candidate|
          candidate.kind == "codeowners" && candidate.summary&.fetch("effective", false)
        end
        entry && new(entry.path, entry.summary.fetch("rules"))
      end

      def initialize(path, rules)
        @path = path
        @rules = rules.map do |rule|
          Rule.new(pattern: rule.fetch("pattern"), owners: rule.fetch("owners"), line: rule["line"])
        end
      end

      def owners_for(file)
        rules.reverse_each.find { |rule| self.class.match?(rule.pattern, file) }&.owners || []
      end

      def owned?(file)
        owners_for(file).any?
      end

      def self.match?(pattern, file)
        directory = pattern.end_with?("/")
        body = pattern.delete_suffix("/")
        anchored = body.start_with?("/") || body.include?("/")
        body = body.delete_prefix("/")
        base = anchored ? body : "**/#{body}"
        globs = directory ? [ "#{base}/**/*" ] : [ base, "#{base}/**/*" ]
        globs.any? { |glob| File.fnmatch(glob, file, MATCH_FLAGS) }
      end
    end
  end
end
