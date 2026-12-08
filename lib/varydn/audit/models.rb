require "prism"

module Varydn
  module Audit
    # The Active Record models under app/models, read from their syntax trees:
    # each class's name, superclass, table, database and the attributes it
    # declares encrypted. Nothing is loaded or run.
    #
    # Encryption is read in the three styles Rails apps use: Active Record
    # encryption (`encrypts`, with `deterministic:`), Lockbox (`has_encrypted`,
    # and `encrypts` in Lockbox before 1.0) and attr_encrypted. Which of them an
    # `encrypts` is depends on the column it writes, which only the schema
    # knows, so that is decided in SensitiveColumns.
    class Models
      # `**/` also matches no directory, so this covers app/models and engines.
      PATHS = [ "**/app/models/**/*.rb" ].freeze
      MATCH_FLAGS = File::FNM_PATHNAME | File::FNM_EXTGLOB
      ROOTS = %w[ActiveRecord::Base ApplicationRecord].freeze
      ENCRYPTING = { encrypts: "encrypts", has_encrypted: "lockbox", attr_encrypted: "attr_encrypted" }.freeze

      Encryption = Data.define(:attribute, :declaration, :deterministic)

      Model = Data.define(:name, :path, :table, :database, :encryptions) do
        def encryption_of(attribute) = encryptions.find { |encryption| encryption.attribute == attribute }
      end

      # A class or module as declared, before inheritance is resolved.
      Declaration = Data.define(:name, :superclass, :path, :table_name, :abstract, :database, :encryptions,
                                :includes)

      attr_reader :models, :problems

      def initialize(repository, schema:)
        @problems = []
        classes, modules = read(repository)
        @declared = classes.to_h { |declaration| [ declaration.name, declaration ] }
        @concerns = modules
        @schema = schema
        @models = classes.filter_map { |declaration| resolve(declaration) }.sort_by(&:name).freeze
        @problems.freeze
      end

      def on_table(database, table)
        models.select { |model| model.database == database && model.table == table }
      end

      private

      def read(repository)
        files = repository.files.select { |file| PATHS.any? { |glob| File.fnmatch(glob, file.path, MATCH_FLAGS) } }
        declarations = files.flat_map { |file| ModelFile.new(file.path, file.read, @problems).declarations }
        declarations.partition(&:superclass)
      end

      def resolve(declaration)
        chain = ancestors(declaration)
        return unless ROOTS.include?(chain.last.superclass)
        return if declaration.abstract || ROOTS.include?(declaration.name)

        database = database_of(chain)
        Model.new(name: declaration.name, path: declaration.path, table: table_of(chain, database), database:,
                  encryptions: encryptions_of(chain).freeze)
      end

      # The database from the nearest connects_to. One the app keeps no dump
      # for shares the primary database's tables, as a second role on the
      # same database does.
      def database_of(chain)
        declared = chain.filter_map(&:database).first
        declared && @schema.tables.any? { |table| table.database == declared } ? declared : Schema::PRIMARY
      end

      # The declaration and its parsed superclasses, nearest first.
      def ancestors(declaration)
        chain = [ declaration ]
        while (parent = superclass_of(chain.last)) && !chain.include?(parent)
          chain << parent
        end
        chain
      end

      # A superclass is written relative to where the class is nested.
      def superclass_of(declaration)
        namespace = declaration.name.split("::")[0...-1]
        namespace.size.downto(0).each do |depth|
          candidate = [ *namespace.first(depth), declaration.superclass ].join("::")
          return @declared[candidate] if @declared.key?(candidate)
        end
        nil
      end

      # Single table inheritance: a subclass of a concrete model shares its
      # table. Otherwise the explicit table_name, or Rails' guess if the
      # schema has it.
      def table_of(chain, database)
        explicit = chain.find(&:table_name)
        return Schema.table_name(explicit.table_name.split(".")) if explicit

        candidates = Inflector.table_candidates(base_class(chain).name)
        candidates.find { |candidate| @schema.table(candidate, database:) } || candidates.first
      end

      # The farthest concrete class: the one whose table a subclass shares.
      def base_class(chain)
        chain.reverse.find { |declaration| !declaration.abstract && !ROOTS.include?(declaration.name) }
      end

      def encryptions_of(chain)
        included = chain.flat_map(&:includes).filter_map { |name| concern(name) }
        (chain + included).flat_map(&:encryptions).uniq(&:attribute)
      end

      def concern(name)
        @concerns.find { |mod| mod.name == name || mod.name.end_with?("::#{name}") }
      end
    end
  end
end
