module Varydn
  module Audit
    # The files a change to which is security sensitive, as globs with a
    # category and the evidence for each: gems in the bundle, the code that
    # uses them, conventional locations, and models holding sensitive columns.
    # A gem nothing references marks only its lockfile, never app paths.
    class SensitivePaths
      CODE_PATHS = [ "**/*.{rb,rake}" ].freeze
      # Tests, schema dumps and migrations name these gems without being them.
      SKIPPED_SEGMENTS = %w[spec test features db].freeze

      Entry = Data.define(:glob, :category, :reasons) do
        def as_json = { "glob" => glob, "category" => category, "reasons" => reasons }
      end

      attr_reader :entries, :problems

      def initialize(repository, sensitive_columns:, rules: Rules.default)
        bundle = Bundle.new(repository)
        evidence = scan(repository, CodeScan.new(active_rules(rules, bundle)))
        @entries = merge([
                           *evidence_entries(evidence), *location_entries(repository, rules),
                           *bundle_entries(bundle, rules, evidence), *data_entries(sensitive_columns)
                         ])
        @problems = bundle.problems
      end

      # `problems` defaults to the bundle's; the caller adds the schema's and
      # the models', since a map built on an unreadable schema is incomplete.
      def as_json(problems: self.problems)
        {
          "status" => entries.any? ? "found" : "none_found",
          "entries" => entries.map(&:as_json),
          "problems" => problems.map { |problem| { "path" => problem.path, "message" => problem.message } }
                                .uniq.sort_by { |problem| [ problem["path"], problem["message"] ] }
        }
      end

      private

      def active_rules(rules, bundle)
        rules.code + rules.gems.filter_map { |name, rule| rule if bundle.locked?(name) }
      end

      def scan(repository, code_scan)
        code_files(repository).flat_map { |file| code_scan.evidence(file.path, file.read) }
      end

      def code_files(repository)
        repository.files.select do |file|
          CODE_PATHS.any? { |glob| File.fnmatch(glob, file.path, Rules::MATCH_FLAGS) } &&
            !file.path.split("/")[0...-1].intersect?(SKIPPED_SEGMENTS)
        end
      end

      def evidence_entries(evidence)
        evidence.group_by { |item| [ item.path, item.rule.category ] }.map do |(path, category), items|
          Entry.new(glob: path, category:, reasons: items.sort_by(&:line).map(&:reason))
        end
      end

      def location_entries(repository, rules)
        rules.locations.flat_map do |location|
          repository.files.filter_map { |file| location.glob_for(file.path) }.uniq.map do |glob|
            Entry.new(glob:, category: location.category, reasons: [ location.reason ])
          end
        end
      end

      def bundle_entries(bundle, rules, evidence)
        used = evidence.filter_map { |item| item.rule.gem }.uniq
        bundle.locks.flat_map do |lock|
          rules.gems.filter_map do |name, rule|
            version = lock.versions[name] or next
            unused = ", and no code references it" unless used.include?(name)
            Entry.new(glob: lock.path, category: rule.category,
                      reasons: [ "#{name} #{version} is in the bundle#{unused}" ])
          end
        end
      end

      def data_entries(sensitive_columns)
        sensitive_columns.by_model.map do |model, columns|
          reasons = columns.map do |column|
            "holds #{column.table}.#{column.column} (#{column.label}, #{column.protection})"
          end
          Entry.new(glob: model.path, category: "sensitive_data", reasons:)
        end
      end

      def merge(entries)
        merged = entries.group_by { |entry| [ entry.glob, entry.category ] }.map do |(glob, category), group|
          Entry.new(glob:, category:, reasons: group.flat_map(&:reasons).uniq.freeze)
        end
        merged.sort_by { |entry| [ entry.glob, entry.category ] }.freeze
      end
    end
  end
end
