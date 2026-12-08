RSpec.describe Varydn::Audit::SensitivePaths do
  around do |example|
    Dir.mktmpdir("varydn-audit-paths") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  attr_reader :root

  def write(relative, contents = "")
    root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  def lockfile(gems, path: "Gemfile.lock")
    specs = gems.map { |name, version| "    #{name} (#{version})\n" }.join
    dependencies = gems.keys.map { |name| "  #{name}\n" }.join
    write(path, "GEM\n  remote: https://rubygems.org/\n  specs:\n#{specs}\nPLATFORMS\n  ruby\n\n" \
                "DEPENDENCIES\n#{dependencies}\nBUNDLED WITH\n   2.6.9\n")
  end

  def sensitive_paths = Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(root)).sensitive_paths

  def entries = sensitive_paths.entries

  def entry(glob, category) = entries.find { |item| item.glob == glob && item.category == category }

  it "classifies one example of every category, each with a reason naming its evidence" do
    lockfile({ "devise" => "4.9.4", "pundit" => "2.5.2", "stripe" => "13.0.0" })
    write("app/models/user.rb", "class User < ApplicationRecord\n  devise :database_authenticatable\nend\n")
    write("app/policies/application_policy.rb", "class ApplicationPolicy\nend\n")
    write("app/services/signer.rb", "class Signer\n  def sign = OpenSSL::HMAC.hexdigest(\"SHA256\", key, body)\nend\n")
    write("app/services/billing.rb", "class Billing\n  def charge = Stripe::PaymentIntent.create(amount: 100)\nend\n")
    write("db/schema.rb",
          "ActiveRecord::Schema[8.1].define do\n  create_table :users do |t|\n    t.string :email\n  end\nend\n")

    expect(entries.map { |item| [ item.glob, item.category, item.reasons ] }).to contain_exactly(
      [ "Gemfile.lock", "auth", [ "devise 4.9.4 is in the bundle" ] ],
      [ "Gemfile.lock", "authz", [ "pundit 2.5.2 is in the bundle, and no code references it" ] ],
      [ "Gemfile.lock", "payments", [ "stripe 13.0.0 is in the bundle" ] ],
      [ "app/models/user.rb", "auth", [ "calls devise (line 2)" ] ],
      [ "app/models/user.rb", "sensitive_data", [ "holds users.email (Email address, plaintext)" ] ],
      [ "app/policies/**/*", "authz", [ "Policy classes decide who may do what" ] ],
      [ "app/services/billing.rb", "payments", [ "references Stripe::PaymentIntent (line 2)" ] ],
      [ "app/services/signer.rb", "crypto", [ "references OpenSSL::HMAC (line 2)" ] ]
    )
  end

  it "marks only the lockfile for a gem no code uses" do
    lockfile({ "stripe" => "13.0.0" })
    write("app/models/order.rb", "class Order < ApplicationRecord\nend\n")

    expect(entries.map(&:glob)).to eq([ "Gemfile.lock" ])
    expect(entry("Gemfile.lock",
                 "payments").reasons).to eq([ "stripe 13.0.0 is in the bundle, and no code references it" ])
  end

  it "does not take an application's own names for a gem that is not locked" do
    lockfile({ "rails" => "8.1.0" })
    write("app/models/pay.rb", "module Pay\nend\n")
    write("app/controllers/posts_controller.rb", "class PostsController\n  def show = authorize(post)\nend\n")

    expect(entries).to be_empty
  end

  it "applies every gem's rules when no lockfile is committed" do
    write("app/controllers/posts_controller.rb", "class PostsController\n  def show = authorize(post)\nend\n")

    expect(entry("app/controllers/posts_controller.rb", "authz").reasons).to eq([ "calls authorize (line 2)" ])
  end

  it "counts Ruby and Rails built ins whatever the bundle holds" do
    lockfile({ "rails" => "8.1.0" })
    write("app/models/account.rb", <<~RUBY)
      class Account < ApplicationRecord
        has_secure_password
        encrypts :notes
        generates_token_for :reset
      end
    RUBY
    write("config/application.rb", "config.active_record.encryption.support_unencrypted_data = false\n")
    write("app/models/session.rb", "class Session\n  def self.find_user(params) = User.authenticate_by(params)\nend\n")

    expect(entry("app/models/account.rb", "auth").reasons)
      .to eq([ "calls has_secure_password (line 2)", "calls generates_token_for (line 4)" ])
    expect(entry("app/models/account.rb", "crypto").reasons).to eq([ "calls encrypts (line 3)" ])
    expect(entry("config/application.rb", "crypto").reasons).to eq([ "calls active_record.encryption (line 1)" ])
    expect(entry("app/models/session.rb", "auth").reasons).to eq([ "calls authenticate_by (line 2)" ])
  end

  it "reads the syntax tree, so names in comments and strings are not evidence" do
    write("app/models/note.rb",
          "# Uses OpenSSL and Stripe\nclass Note\n  BODY = \"Stripe::Charge has_secure_password\"\nend\n")

    expect(entries).to be_empty
  end

  it "names a constant in full and keeps the first line of each" do
    write("lib/keys.rb", <<~RUBY)
      module Keys
        def self.load = ::OpenSSL::PKey.read(pem)
        def self.again = OpenSSL::PKey.read(pem)
        def self.dynamic = key_class::PKey
      end
    RUBY

    expect(entry("lib/keys.rb", "crypto").reasons).to eq([ "references OpenSSL::PKey (line 2)" ])
  end

  it "skips tests, schema dumps and migrations" do
    write("spec/support/stripe.rb", "Stripe.api_key = 'sk_test'\n")
    write("test/models/user_test.rb", "OpenSSL::Digest.hexdigest('SHA256', 'x')\n")
    write("db/migrate/20260101000000_backfill.rb", "OpenSSL::Random.random_bytes(8)\n")

    expect(entries).to be_empty
  end

  it "marks conventional locations, in engines too" do
    write("engines/billing/app/policies/invoice_policy.rb", "class InvoicePolicy\nend\n")
    write("app/controllers/users/sessions_controller.rb", "class Users::SessionsController\nend\n")
    write("app/controllers/passwords_controller.rb", "class PasswordsController\nend\n")
    write("config/credentials/production.yml.enc", "ciphertext")
    write("config/credentials/production.key", "key")
    write("app/models/policies.rb", "class Policies\nend\n")

    expect(entries.map { |item| [ item.glob, item.category ] }).to contain_exactly(
      [ "app/controllers/passwords_controller.rb", "auth" ],
      [ "app/controllers/users/sessions_controller.rb", "auth" ],
      [ "config/credentials/production.key", "crypto" ],
      [ "config/credentials/production.yml.enc", "crypto" ],
      [ "engines/billing/app/policies/**/*", "authz" ]
    )
  end

  it "merges evidence and location reasons for the same file" do
    lockfile({ "devise" => "4.9.4" })
    write("app/controllers/sessions_controller.rb", "class SessionsController < Devise::SessionsController\nend\n")

    expect(entry("app/controllers/sessions_controller.rb", "auth").reasons)
      .to eq([ "references Devise::SessionsController (line 1)",
               "Signs people in, resets passwords or creates accounts" ])
  end

  it "reads every lockfile in the repository" do
    lockfile({ "braintree" => "4.20.0" }, path: "services/billing/Gemfile.lock")
    lockfile({ "rails" => "8.1.0" })
    write("services/billing/app/gateway.rb", "Braintree::Gateway.new\n")

    expect(entries.map { |item| [ item.glob, item.category ] }).to contain_exactly(
      [ "services/billing/Gemfile.lock", "payments" ], [ "services/billing/app/gateway.rb", "payments" ]
    )
  end

  it "records which security gems put a lockfile on the map, and none for other files" do
    lockfile({ "devise" => "5.0.4", "warden" => "1.2.9", "sidekiq" => "8.1.8" })
    write("app/policies/post_policy.rb", "class PostPolicy\nend\n")

    expect(entry("Gemfile.lock", "auth").gems).to eq(Set["devise", "warden"])
    expect(entry("app/policies/**/*", "authz").gems).to be_nil
  end

  it "reports a lockfile Bundler cannot read" do
    write("Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n  specs:\n<<<<<<< HEAD\n    rails (8.1.0)\n")
    write("app/controllers/posts_controller.rb", "class PostsController\n  def show = authorize(post)\nend\n")

    expect(sensitive_paths.problems.map(&:message)).to eq([ "Your Gemfile.lock contains merge conflicts." ])
    expect(entry("app/controllers/posts_controller.rb", "authz")).not_to be_nil
  end

  it "serializes an entry" do
    write("app/policies/post_policy.rb", "class PostPolicy\nend\n")

    expect(entries.first.as_json).to eq(
      "glob" => "app/policies/**/*", "category" => "authz", "reasons" => [ "Policy classes decide who may do what" ]
    )
  end

  describe Varydn::Audit::SensitivePaths::Rules do
    let(:document) do
      { "version" => 1, "categories" => { "auth" => "Authentication" }, "gems" => {}, "code" => [], "paths" => [] }
    end

    it "names a known category for every rule and location" do
      rules = described_class.default
      used = rules.gems.values.map(&:category) + rules.code.map(&:category) + rules.locations.map(&:category)

      expect(used.uniq - rules.categories.keys).to be_empty
      expect(rules.version).to eq(1)
    end

    it "refuses a gem with nothing to look for" do
      expect { described_class.new(document.merge("gems" => { "devise" => { "category" => "auth" } })) }
        .to raise_error(Varydn::Audit::Error, /devise names no constant or call/)
    end

    it "refuses an unknown category" do
      expect { described_class.new(document.merge("code" => [ { "category" => "nope", "calls" => [ "x" ] } ])) }
        .to raise_error(Varydn::Audit::Error, /unknown category nope/)
    end

    it "refuses a location naming both a directory and files" do
      location = { "category" => "auth", "directory" => "app/auth", "files" => [ "x.rb" ], "reason" => "Auth" }

      expect { described_class.new(document.merge("paths" => [ location ])) }
        .to raise_error(Varydn::Audit::Error, /both a directory and files/)
    end

    it "finds nothing when no rule is active" do
      scan = Varydn::Audit::SensitivePaths::CodeScan.new([])

      expect(scan.evidence("app/x.rb", "OpenSSL::Digest")).to be_empty
    end
  end
end
