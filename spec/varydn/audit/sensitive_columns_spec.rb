RSpec.describe Varydn::Audit::SensitiveColumns do
  around do |example|
    Dir.mktmpdir("varydn-audit-sensitive") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  attr_reader :root

  def write(relative, contents)
    root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  def subject_under_test = Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(root))

  def columns = subject_under_test.sensitive_columns.columns

  def column(table, name) = columns.find { |entry| entry.table == table && entry.column == name }

  def schema(tables)
    body = tables.map do |table, names|
      "  create_table #{table.inspect} do |t|\n#{names.map { |name| "    t.string #{name.inspect}\n" }.join}  end\n"
    end
    write("db/schema.rb", "ActiveRecord::Schema[8.1].define do\n#{body.join}end\n")
  end

  def model(path, source) = write("app/models/#{path}", source)

  # A realistic column for every term in the vocabulary.
  let(:fixture_columns) do
    {
      "ssn" => "ssn", "tax_id" => "tax_id", "tin" => "vendor_tin", "national_id" => "national_insurance_number",
      "passport" => "passport_number", "drivers_license" => "drivers_license", "date_of_birth" => "date_of_birth",
      "dob" => "dob", "email" => "email", "phone" => "mobile_number", "ip_address" => "ip_address",
      "ip" => "last_sign_in_ip", "postal_code" => "postal_code", "zip" => "billing_zip", "address" => "street_address",
      "person_name" => "last_name", "geolocation" => "latitude", "coordinates" => "home_lng",
      "biometric" => "face_template", "special_category" => "ethnicity", "race" => "race",
      "medical_record_number" => "mrn", "diagnosis" => "diagnosis_code", "medication" => "current_medications",
      "rx" => "rx", "allergy" => "allergies", "medical_history" => "medical_history", "treatment" => "treatment_plan",
      "lab_result" => "lab_results", "vitals" => "blood_pressure", "health_insurance" => "insurance_member_id",
      "clinical_notes" => "clinical_notes", "sensitive_condition" => "hiv_status", "immunization" => "vaccinations",
      "card_number" => "card_number", "pan" => "pan", "card_security_code" => "cvv", "card_expiry" => "card_expiry",
      "cardholder_name" => "cardholder_name", "bank_account" => "iban", "track_data" => "track2"
    }
  end

  it "misses no vocabulary term in an app with one column per term" do
    schema("records" => fixture_columns.values + %w[assn zip_file email_verified_at notes status])

    expect(fixture_columns.keys).to match_array(Varydn::Audit::Vocabulary.default.terms.map(&:id))
    expect(columns.to_h { |entry| [ entry.term, entry.column ] }).to eq(fixture_columns)
  end

  describe "the three encryption styles" do
    before do
      schema(
        "patients" => %w[ssn email phone_ciphertext address_ciphertext encrypted_mrn encrypted_mrn_iv dob date_of_birth
                         phone_bidx],
        "lab_results" => %w[encrypted_diagnosis allergies_ciphertext]
      )
      model("patient.rb", <<~RUBY)
        class Patient < ApplicationRecord
          encrypts :ssn
          encrypts :email, deterministic: true, downcase: true
          has_encrypted :phone
          encrypts :address
          attr_encrypted :mrn, key: -> { Rails.application.credentials.mrn_key }
        end
      RUBY
      model("lab_result.rb", "class LabResult < ApplicationRecord\nend\n")
    end

    it "tells encrypted from plaintext, naming the library that wrote each column" do
      expect(columns.to_h { |entry| [ "#{entry.table}.#{entry.column}", [ entry.protection, entry.scheme ] ] }).to eq(
        "patients.ssn" => %w[encrypted active_record],
        "patients.email" => %w[encrypted active_record],
        "patients.phone_ciphertext" => %w[encrypted lockbox],
        "patients.address_ciphertext" => %w[encrypted lockbox],
        "patients.encrypted_mrn" => %w[encrypted attr_encrypted],
        "patients.dob" => [ "plaintext", nil ],
        "patients.date_of_birth" => [ "plaintext", nil ],
        "lab_results.encrypted_diagnosis" => %w[unverified attr_encrypted],
        "lab_results.allergies_ciphertext" => %w[unverified lockbox]
      )
    end

    it "notes deterministic encryption" do
      expect(column("patients", "email")).to have_attributes(deterministic: true)
      expect(column("patients", "ssn")).to have_attributes(deterministic: false)
    end

    it "classifies a stored column by the attribute it holds, and skips columns only supporting encryption" do
      expect(column("patients", "encrypted_mrn")).to have_attributes(term: "medical_record_number", category: "phi")
      expect(column("patients", "encrypted_mrn_iv")).to be_nil
      expect(column("patients", "phone_bidx")).to be_nil
    end

    it "does not take an Active Record encrypts for a plaintext column a Lockbox declaration names" do
      schema("patients" => %w[ssn ssn_ciphertext])
      model("patient.rb", "class Patient < ApplicationRecord\n  has_encrypted :ssn\nend\n")

      expect(column("patients", "ssn").protection).to eq("plaintext")
      expect(column("patients", "ssn_ciphertext").protection).to eq("encrypted")
    end
  end

  it "reports a hashed column as hashed" do
    schema("users" => %w[email_digest canonical_email_hash])

    expect(columns.map(&:protection)).to eq(%w[hashed hashed])
  end

  describe "mapping tables to models" do
    it "follows table_name, namespaces, nested model classes and single table inheritance" do
      schema("people" => %w[email], "legacy_patients" => %w[ssn], "invoices" => %w[iban], "post_comments" => %w[phone],
             "accounts" => %w[email])
      model("person.rb", "class Person < ApplicationRecord\nend\n")
      model("patient.rb", "class Patient < ApplicationRecord\n  self.table_name = \"legacy_patients\"\nend\n")
      model("billing/invoice.rb", "module Billing\n  class Invoice < ApplicationRecord\n  end\nend\n")
      model("post.rb", "class Post < ApplicationRecord\n  class Comment < ApplicationRecord\n  end\nend\n")
      model("account.rb", "class Account < ApplicationRecord\n  encrypts :email\nend\n")
      model("admin.rb", "class Admin < Account\nend\n")

      expect(columns.to_h { |entry| [ entry.table, entry.models.map(&:name) ] }).to eq(
        "accounts" => %w[Account Admin], "invoices" => %w[Billing::Invoice], "legacy_patients" => %w[Patient],
        "people" => %w[Person], "post_comments" => %w[Post::Comment]
      )
      expect(column("accounts", "email")).to be_encrypted
    end

    it "reports a table no model maps to by its name, and skips plain Ruby classes and abstract ones" do
      schema("oauth_access_tokens" => %w[last_used_ip], "patients" => %w[ssn])
      model("application_record.rb", "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\nend\n")
      model("health_record.rb", "class HealthRecord < ApplicationRecord\n  self.abstract_class = true\nend\n")
      model("patient.rb", "class Patient < HealthRecord\nend\n")
      model("importer.rb", "class Importer\nend\n")
      model("report.rb", "class Report < Struct.new(:ssn)\nend\n")

      expect(column("oauth_access_tokens", "last_used_ip").models).to be_empty
      expect(subject_under_test.models.models.map(&:name)).to eq(%w[Patient])
      expect(column("patients", "ssn").models.map(&:name)).to eq(%w[Patient])
    end

    it "reads encryption a model includes from a concern" do
      schema("patients" => %w[ssn email])
      model("concerns/protected_identity.rb", <<~RUBY)
        module ProtectedIdentity
          extend ActiveSupport::Concern

          included do
            encrypts :ssn
          end
        end
      RUBY
      model("patient.rb", "class Patient < ApplicationRecord\n  include ProtectedIdentity\nend\n")

      expect(columns.to_h do |entry|
        [ entry.column, entry.protection ]
      end).to eq("ssn" => "encrypted", "email" => "plaintext")
    end

    it "maps a model to its own database when the app dumps that database, and to the primary one otherwise" do
      schema("users" => %w[email])
      write("db/animals_schema.rb", %(create_table "owners" do |t|\n  t.string "phone"\nend\n))
      model("animals_record.rb", <<~RUBY)
        class AnimalsRecord < ApplicationRecord
          self.abstract_class = true
          connects_to database: { writing: :animals, reading: :animals_replica }
        end
      RUBY
      model("owner.rb", "class Owner < AnimalsRecord\n  encrypts :phone\nend\n")
      model("admin_record.rb", <<~RUBY)
        class AdminRecord < ApplicationRecord
          self.abstract_class = true
          connects_to database: { writing: :admin }
        end
      RUBY
      model("user.rb", "class User < AdminRecord\nend\n")

      expect(columns.to_h do |entry|
        [ [ entry.database, entry.table ], [ entry.models.map(&:name), entry.protection ] ]
      end)
        .to eq(%w[animals owners] => [ %w[Owner], "encrypted" ],
               %w[primary users] => [ %w[User], "plaintext" ])
    end

    it "keeps reading after a model that does not parse, and reports it" do
      schema("patients" => %w[ssn])
      model("broken.rb", "class Broken < ApplicationRecord\n  def oops(\nend\n")
      model("patient.rb", "class Patient < ApplicationRecord\n  encrypts :ssn\nend\n")

      expect(column("patients", "ssn")).to be_encrypted
      expect(subject_under_test.models.problems)
        .to contain_exactly(have_attributes(path: "app/models/broken.rb",
                                            message: match(/\Aline \d+: .+ \(and \d+ more\)\z/)))
    end

    it "reads models in engines too" do
      schema("patients" => %w[ssn])
      write("engines/clinical/app/models/patient.rb", "class Patient < ApplicationRecord\n  encrypts :ssn\nend\n")

      expect(column("patients", "ssn")).to be_encrypted
    end
  end

  it "serializes each column and groups them by model" do
    schema("patients" => %w[ssn])
    model("patient.rb", "class Patient < ApplicationRecord\nend\n")
    sensitive = subject_under_test.sensitive_columns

    expect(sensitive.columns.map(&:as_json)).to contain_exactly(
      "database" => "primary", "table" => "patients", "column" => "ssn", "type" => "string", "category" => "pii",
      "term" => "ssn", "label" => "Social Security number", "models" => %w[Patient], "protection" => "plaintext",
      "scheme" => nil, "deterministic" => false
    )
    expect(sensitive.by_model.transform_keys(&:name).transform_values { |list| list.map(&:column) })
      .to eq("Patient" => %w[ssn])
  end
end
