require "yaml"

module Varydn
  module Audit
    class SensitivePaths
      # What marks a file as sensitive, from data/sensitive_paths.yml.
      class Rules
        PATH = File.expand_path("../../../../data/sensitive_paths.yml", __dir__)
        MATCH_FLAGS = File::FNM_PATHNAME | File::FNM_EXTGLOB

        # One gem's or one built in's constants and calls. `gem` is nil for a
        # built in, which counts whatever the bundle holds.
        Rule = Data.define(:category, :gem, :constants, :calls)

        Location = Data.define(:category, :reason, :directory, :files) do
          # The glob this file is sensitive under, or nil.
          def glob_for(path)
            if directory
              prefix = path[%r{\A(?:.*/)?(?=#{Regexp.escape(directory)}/)}]
              "#{prefix}#{directory}/**/*" if prefix
            elsif files.any? { |pattern| File.fnmatch("**/#{pattern}", path, MATCH_FLAGS) }
              path
            end
          end
        end

        attr_reader :version, :categories, :gems, :code, :locations

        def self.default = @default ||= new(YAML.safe_load_file(PATH, aliases: false))

        def initialize(document)
          @version = document.fetch("version")
          @categories = document.fetch("categories").freeze
          @gems = gem_rules(document.fetch("gems"))
          @code = document.fetch("code").map { |entry| rule(entry, nil) }.freeze
          @locations = document.fetch("paths").map { |entry| location(entry) }.freeze
        end

        private

        def gem_rules(entries) = entries.to_h { |name, entry| [ name, rule(entry, name) ] }.freeze

        def rule(entry, gem)
          constants = entry.fetch("constants", []).freeze
          calls = entry.fetch("calls", []).freeze
          if (constants + calls).empty?
            raise Error,
                  "#{gem || "a code rule"} names no constant or call, so its use cannot be seen"
          end

          Rule.new(category: category(entry), gem:, constants:, calls:)
        end

        def location(entry)
          directory = entry["directory"]
          files = entry.fetch("files", []).freeze
          raise Error, "a path names both a directory and files" if directory && files.any?

          Location.new(category: category(entry), reason: entry.fetch("reason"), directory:, files:)
        end

        def category(entry)
          entry.fetch("category").tap do |name|
            raise Error, "unknown category #{name} in data/sensitive_paths.yml" unless @categories.key?(name)
          end
        end
      end
    end
  end
end
