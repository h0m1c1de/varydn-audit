RSpec.describe Varydn::Audit::Codeowners do
  def owners(rules, file)
    parsed = rules.map { |pattern, *names| { "pattern" => pattern, "owners" => names } }
    described_class.new(".github/CODEOWNERS", parsed).owners_for(file)
  end

  {
    [ "*.rb", "app/models/patient.rb" ] => true,
    [ "patient.rb", "app/models/patient.rb" ] => true,
    [ "/patient.rb", "app/models/patient.rb" ] => false,
    [ "app/models/", "app/models/concerns/phi.rb" ] => true,
    [ "/app/models/", "engines/app/models/patient.rb" ] => false,
    [ "models/", "engines/billing/app/models/invoice.rb" ] => true,
    [ "app/models", "app/models/patient.rb" ] => true,
    [ "app/*", "app/models/patient.rb" ] => true,
    [ "docs/*.md", "docs/guides/setup.md" ] => false,
    [ "app/**/policy.rb", "app/a/b/policy.rb" ] => true
  }.each do |(pattern, file), expected|
    it "#{expected ? "matches" : "does not match"} #{file} with #{pattern}" do
      expect(described_class.match?(pattern, file)).to be(expected)
    end
  end

  it "lets the last matching rule win, and a rule with no owners leaves the file unowned" do
    rules = [ [ "*", "@acme/everyone" ], [ "app/policies/" ], [ "app/policies/admin_policy.rb", "@acme/security" ] ]

    expect(owners(rules, "README.md")).to eq([ "@acme/everyone" ])
    expect(owners(rules, "app/policies/patient_policy.rb")).to eq([])
    expect(owners(rules, "app/policies/admin_policy.rb")).to eq([ "@acme/security" ])
  end

  it "reads only the CODEOWNERS file GitHub uses" do
    Dir.mktmpdir("varydn-audit-codeowners") do |directory|
      root = Pathname(directory)
      root.join(".github").mkpath
      root.join(".github/CODEOWNERS").write("* @acme/github\n")
      root.join("CODEOWNERS").write("* @acme/root\n")
      configuration = Varydn::Audit::AgentConfiguration.new(Varydn::Audit::Repository.new(root))

      expect(described_class.from(configuration)).to have_attributes(path: ".github/CODEOWNERS")
    end
  end
end
