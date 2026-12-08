module Varydn
  module Audit
    # The tables and columns a Rails app declares, read from its schema dumps:
    # db/schema.rb and db/structure.sql, and db/<name>_schema.rb or
    # db/<name>_structure.sql for each further database. Neither format is ever
    # executed. Where an app keeps both formats for one database, one of them is
    # usually stale, so their columns are united: a sensitive column missing
    # from the map is worse than one listed twice.
    class Schema
      Column = Data.define(:name, :type)

      Table = Data.define(:database, :name, :columns, :paths) do
        def column_names = columns.map(&:name)
      end

      # A dump that could only partly be read. What was read is still used.
      Problem = Data.define(:path, :message)

      PRIMARY = "primary".freeze
      # Rails' own bookkeeping, dumped to structure.sql but never to schema.rb.
      INTERNAL_TABLES = %w[ar_internal_metadata schema_migrations].freeze
      DUMPS = {
        %r{\Adb/(?:(?<database>[a-z0-9_]+)_)?schema\.rb\z} => :RubyReader,
        %r{\Adb/(?:(?<database>[a-z0-9_]+)_)?structure\.sql\z} => :SqlReader
      }.freeze

      # Postgres resolves unqualified names to public, so public.users and
      # users are the same table. Other schemas keep their qualifier.
      # One message for a file Prism could only partly parse: the first error,
      # since the rest usually follow from it.
      def self.syntax_problem(result)
        first, *rest = result.errors
        return unless first

        message = "line #{first.location.start_line}: #{first.message}"
        rest.empty? ? message : "#{message} (and #{rest.size} more)"
      end

      def self.table_name(parts)
        parts = parts.drop(1) if parts.size > 1 && parts.first == "public"
        parts.join(".")
      end

      # One dump file, and the database it describes.
      Dump = Data.define(:file, :database, :reader) do
        def path = file.path
        def read = reader.new(file.read)
      end

      # One table as one dump declares it, before dumps are united.
      Found = Data.define(:dump, :name, :columns) do
        def key = [ dump.database, name ]
        def path = dump.path
      end

      attr_reader :tables, :problems, :paths

      def initialize(repository)
        dumps = repository.files.filter_map { |file| dump(file) }
        read = dumps.map { |dump| [ dump, dump.read ] }
        @paths = dumps.map(&:path).freeze
        @problems = problems_of(read).freeze
        @tables = merge(read).freeze
      end

      def found? = paths.any?

      def table(name, database: PRIMARY)
        tables.find { |table| table.database == database && table.name == name }
      end

      private

      def dump(file)
        DUMPS.each do |pattern, reader|
          match = pattern.match(file.path)
          return Dump.new(file:, database: match[:database] || PRIMARY, reader: self.class.const_get(reader)) if match
        end
        nil
      end

      def problems_of(read)
        read.flat_map { |dump, reader| reader.problems.map { |message| Problem.new(path: dump.path, message:) } }
      end

      def merge(read)
        found = read.flat_map do |dump, reader|
          reader.tables.except(*INTERNAL_TABLES).map { |name, columns| Found.new(dump:, name:, columns:) }
        end
        found.group_by(&:key).sort.map { |_key, group| united(group) }
      end

      def united(group)
        Table.new(database: group.first.dump.database, name: group.first.name,
                  columns: group.flat_map(&:columns).uniq(&:name).freeze, paths: group.map(&:path).uniq.freeze)
      end
    end
  end
end
