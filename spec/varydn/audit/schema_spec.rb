RSpec.describe Varydn::Audit::Schema do
  around do |example|
    Dir.mktmpdir("varydn-audit-schema") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  attr_reader :root

  def write(relative, contents)
    root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  def schema = described_class.new(Varydn::Audit::Repository.new(root))

  def column_sets(schema) = schema.tables.to_h { |table| [ [ table.database, table.name ], table.column_names.sort ] }

  # One schema in the shapes Rails' Ruby dumper writes, and the same schema as
  # pg_dump writes it.
  def ruby_schema = <<~RUBY
    ActiveRecord::Schema[8.1].define(version: 2026_12_01_000000) do
      enable_extension "pgcrypto"

      create_table "patients", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
        t.string "full_name", null: false
        t.string "ssn"
        t.date "date_of_birth"
        t.references "clinic", type: :uuid, foreign_key: true
        t.references "insurer", polymorphic: true
        t.column "mrn", :string, limit: 20
        t.text "notes", "allergies"
        t.timestamps
        t.index [ "ssn" ], unique: true
        t.check_constraint "char_length(ssn) = 11"
      end

      create_table "clinics", primary_key: "code", id: :string, force: :cascade do |t|
        t.string "name"
      end

      create_table "visits", primary_key: [ "patient_id", "occurred_at" ], force: :cascade do |t|
        t.uuid "patient_id", null: false
        t.datetime "occurred_at", null: false
      end

      create_table "billing.invoices", id: false, force: :cascade do |t|
        t.bigint "patient_card_number"
      end

      add_column "patients", "email", :string
      add_foreign_key "patients", "clinics"
    end
  RUBY

  def sql_schema = <<~SQL
    SET statement_timeout = 0;
    CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;

    -- A function whose body is full of semicolons and looks like DDL.
    CREATE FUNCTION public.touch() RETURNS trigger
        LANGUAGE plpgsql
        AS $_$
    BEGIN
      EXECUTE 'CREATE TABLE decoy (secret text)';
      NEW.updated_at := now();
      RETURN NEW;
    END;
    $_$;

    CREATE TABLE public.patients (
        id uuid DEFAULT gen_random_uuid() NOT NULL,
        full_name character varying NOT NULL,
        ssn character varying,
        date_of_birth date,
        clinic_id uuid,
        insurer_type character varying,
        insurer_id bigint,
        mrn character varying(20),
        notes text,
        allergies text,
        created_at timestamp(6) without time zone NOT NULL,
        updated_at timestamp(6) without time zone NOT NULL,
        CONSTRAINT chk_rails_ssn CHECK ((char_length((ssn)::text) = 11))
    );

    CREATE TABLE public.clinics (
        code character varying NOT NULL,
        name character varying
    );

    CREATE TABLE public.visits (
        patient_id uuid NOT NULL,
        occurred_at timestamp(6) without time zone NOT NULL
    );

    /* A schema of its own; a semicolon here; does not end anything. */
    CREATE TABLE billing.invoices (
        patient_card_number bigint
    );

    ALTER TABLE ONLY public.patients ADD COLUMN email character varying;
    ALTER TABLE ONLY public.patients
        ADD CONSTRAINT patients_pkey PRIMARY KEY (id);
    ALTER TABLE ONLY public.patients
        ADD CONSTRAINT fk_rails_clinic FOREIGN KEY (clinic_id) REFERENCES public.clinics(code);
  SQL

  describe "the two formats" do
    it "yield identical tables and columns for the same schema" do
      write("db/schema.rb", ruby_schema)
      from_ruby = column_sets(schema)
      root.join("db/schema.rb").delete
      write("db/structure.sql", sql_schema)

      expect(column_sets(schema)).to eq(from_ruby)
      expect(from_ruby).to eq(
        [ "primary", "billing.invoices" ] => %w[patient_card_number],
        %w[primary clinics] => %w[code name],
        %w[primary patients] => %w[allergies clinic_id created_at date_of_birth email full_name id insurer_id
                                   insurer_type mrn notes ssn updated_at],
        %w[primary visits] => %w[occurred_at patient_id]
      )
    end

    it "unites both when an app keeps both for one database, naming each dump a table came from" do
      write("db/schema.rb", ruby_schema)
      write("db/structure.sql", "CREATE TABLE patients (id uuid, passport_number text);")

      patients = schema.table("patients")

      expect(patients.column_names).to include("ssn", "passport_number")
      expect(patients.paths).to eq(%w[db/schema.rb db/structure.sql])
      expect(schema.table("clinics").paths).to eq(%w[db/schema.rb])
    end
  end

  describe "databases" do
    it "reads each further database's dump under its own name" do
      write("db/schema.rb", %(create_table "users" do |t|\n  t.string "email"\nend\n))
      write("db/animals_schema.rb", %(create_table "dogs" do |t|\n  t.string "chip_number"\nend\n))
      write("db/queue_structure.sql", "CREATE TABLE jobs (id bigint, arguments text);")

      expect(schema.tables.map { |table| [ table.database, table.name ] })
        .to eq([ %w[animals dogs], %w[primary users], %w[queue jobs] ])
      expect(schema.paths).to eq(%w[db/animals_schema.rb db/queue_structure.sql db/schema.rb])
    end

    it "ignores files that are not dumps, and reports nothing found without them" do
      write("db/seeds.rb", %(create_table "seeded" do |t|\nend\n))
      write("engines/billing/db/schema.rb", %(create_table "invoices" do |t|\nend\n))

      expect(schema).not_to be_found
      expect(schema.tables).to be_empty
    end

    it "leaves out Rails' own bookkeeping tables" do
      write("db/structure.sql", <<~SQL)
        CREATE TABLE public.ar_internal_metadata (key character varying NOT NULL, value character varying);
        CREATE TABLE public.schema_migrations (version character varying NOT NULL);
        CREATE TABLE public.users (id bigint);
      SQL

      expect(schema.tables.map(&:name)).to eq(%w[users])
    end
  end

  describe "schema.rb" do
    it "is parsed, never run" do
      marker = root.join("ran")
      write("db/schema.rb", <<~RUBY)
        File.write(#{marker.to_s.inspect}, "executed")
        system("touch #{marker}")
        create_table "users" do |t|
          t.string "email"
          `touch #{marker}`
        end
        raise "stop"
      RUBY

      expect(schema.table("users").column_names).to eq(%w[id email])
      expect(marker).not_to exist
    end

    it "keeps what it could read from a file with a syntax error, and reports the error" do
      write("db/schema.rb", %(create_table "users" do |t|\n  t.string "email"\nend\ncreate_table "broken" do |t|\n))

      expect(schema.table("users").column_names).to eq(%w[id email])
      expect(schema.problems.first).to have_attributes(path: "db/schema.rb", message: start_with("line "))
    end

    it "reads only calls on the block's own parameter" do
      write("db/schema.rb", <<~RUBY)
        create_table "users" do |table|
          table.string "email"
          other.string "not_a_column"
          string "not_one_either"
        end
      RUBY

      expect(schema.table("users").column_names).to eq(%w[id email])
    end

    it "skips a create_table it cannot name, or one called on a receiver" do
      write("db/schema.rb", <<~RUBY)
        create_table table_name do |t|
          t.string "email"
        end
        connection.create_table "elsewhere" do |t|
        end
        create_table "users"
      RUBY

      expect(schema.tables.map(&:name)).to eq(%w[users])
    end
  end

  describe "structure.sql" do
    def columns(sql, table = "patients")
      write("db/structure.sql", sql)
      schema.table(table)&.columns&.map { |column| [ column.name, column.type ] }
    end

    it "keeps quoted identifiers exactly, folding unquoted ones as Postgres does" do
      expect(columns(<<~SQL, "Patient Records"))
        .to eq([ [ "MRN", "text" ], [ %(Say "hi"), "text" ], [ "ssn", "text" ] ])
        CREATE TABLE "Patient Records" ("MRN" text, "Say ""hi""" text, SSN text);
      SQL
    end

    it "reads schema qualified names, quoted or not, dropping only public" do
      write("db/structure.sql", <<~SQL)
        CREATE TABLE "public"."patients" (id bigint);
        CREATE TABLE "billing".invoices (id bigint);
      SQL

      expect(schema.tables.map(&:name)).to eq(%w[billing.invoices patients])
    end

    it "reads column definitions spread over several lines" do
      expect(columns(<<~SQL))
        .to eq([ [ "id", "bigint" ], [ "balance", "numeric(12,2)" ], [ "ssn", "character varying(11)" ] ])
        CREATE TABLE patients (
            id
                bigint
                NOT NULL,
            balance numeric(
                12, 2
            ) DEFAULT 0.0,
            ssn character varying(11)
                CONSTRAINT ssn_length CHECK ((char_length((ssn)::text) = 11))
        );
      SQL
    end

    it "takes key as a column in Postgres and as an index clause in MySQL" do
      expect(columns("CREATE TABLE patients (key character varying NOT NULL, index integer);"))
        .to eq([ [ "key", "character varying" ], [ "index", "integer" ] ])
      expect(columns(<<~SQL)).to eq([ [ "id", "bigint" ], [ "key", "varchar(255)" ] ])
        CREATE TABLE `patients` (
          `id` bigint NOT NULL AUTO_INCREMENT,
          `key` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
          PRIMARY KEY (`id`),
          UNIQUE KEY `index_patients_on_key` (`key`),
          KEY `index_patients_on_id` (`id`),
          FULLTEXT KEY `index_patients_fulltext` (`key`)
        ) ENGINE=InnoDB;
      SQL
    end

    it "is not fooled by semicolons and DDL inside strings, comments and dollar quoted bodies" do
      write("db/structure.sql", <<~SQL)
        COMMENT ON TABLE patients IS 'CREATE TABLE fake (a int); still a comment';
        -- CREATE TABLE commented (a int);
        CREATE FUNCTION f() RETURNS void AS $body$ CREATE TABLE inside (a int); $body$ LANGUAGE sql;
        CREATE FUNCTION g() RETURNS void AS $$ SELECT 1; $$ LANGUAGE sql;
        CREATE TABLE patients (note text DEFAULT E'it''s; \\'fine\\'', id bigint);
      SQL

      expect(schema.tables.map(&:name)).to eq(%w[patients])
      expect(schema.table("patients").column_names).to eq(%w[note id])
    end

    it "reads ADD COLUMN in its forms and ignores ADD CONSTRAINT" do
      write("db/structure.sql", <<~SQL)
        CREATE TABLE IF NOT EXISTS patients (id bigint);
        ALTER TABLE ONLY patients ADD COLUMN IF NOT EXISTS ssn text, ADD mrn text, ADD CONSTRAINT pk PRIMARY KEY (id);
        ALTER TABLE IF EXISTS patients* ADD COLUMN email text;
        ALTER TABLE patients ALTER COLUMN id SET DEFAULT 1;
        ALTER TABLE clinics ADD COLUMN name text;
      SQL

      expect(schema.table("patients").column_names).to eq(%w[id ssn mrn email])
      expect(schema.table("clinics").column_names).to eq(%w[name])
    end

    it "skips tables with no column list of their own" do
      write("db/structure.sql", <<~SQL)
        CREATE UNLOGGED TABLE caches (key text);
        CREATE TABLE events_2026 PARTITION OF events FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');
        CREATE TABLE report AS SELECT 1;
        CREATE OR REPLACE VIEW v AS SELECT 1;
        CREATE INDEX index_caches ON caches (key);
      SQL

      expect(schema.tables.map(&:name)).to eq(%w[caches])
    end

    it "reads what precedes a quote left open by a truncated dump" do
      write("db/structure.sql", "CREATE TABLE patients (id bigint);\nCREATE TABLE notes (body text DEFAULT 'unfinished")

      expect(schema.table("patients").column_names).to eq(%w[id])
      expect(schema.problems).to be_empty
    end
  end

  it "is built once per assessment and shared through the subject" do
    write("db/schema.rb", %(create_table "users" do |t|\nend\n))
    subject = Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(root))

    expect(subject.schema).to be(subject.schema)
    expect(subject.schema.table("users").column_names).to eq(%w[id])
  end
end
