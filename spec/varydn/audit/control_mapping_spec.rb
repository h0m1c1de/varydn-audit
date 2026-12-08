require "yaml"

RSpec.describe Varydn::Audit::ControlMapping do
  subject(:mapping) { described_class.default }

  let(:document) { YAML.safe_load_file(described_class::PATH, aliases: false) }

  # Every rule id the tool can emit. Literal ids are read from the source, so
  # a new check cannot ship without a mapping decision. Ids built by
  # interpolation come from the definitions that build them.
  def emitted_rule_ids
    expect(rule_ids_in_source(/rule_id: "([^"]*#\{[^"]*)"/))
      .to contain_exactly("governance.\#{self.class::ID}", "agent.review_bypass.\#{phrase.id}")

    rule_ids_in_source(/rule_id: "([a-z0-9._]+)"/) + interpolated_rule_ids + Varydn::Audit::Secrets::ORDER.keys
  end

  def rule_ids_in_source(pattern)
    Dir[File.expand_path("../../../lib/**/*.rb", __dir__)].flat_map do |path|
      File.read(path, encoding: "UTF-8").scan(pattern).flatten
    end
  end

  def interpolated_rule_ids
    Varydn::Audit::Governance.checks.map { |check| "governance.#{check::ID}" } +
      Varydn::Audit::Checks::ReviewBypass.phrases.map { |phrase| "agent.review_bypass.#{phrase.id}" }
  end

  it "maps every rule the tool can emit or marks it unmapped" do
    unaccounted = emitted_rule_ids.uniq.reject { |rule_id| mapping.accounted_for?(rule_id) }

    expect(unaccounted).to be_empty
  end

  it "names no rule the tool cannot emit" do
    expect(mapping.rule_ids + mapping.unmapped.to_a - emitted_rule_ids).to be_empty
  end

  it "holds nothing but control ids and short titles" do
    expect(document.keys).to contain_exactly("version", "frameworks", "rules", "unmapped")

    document.fetch("frameworks").each_value do |framework|
      expect(framework.keys).to contain_exactly("name", "controls")
      expect(framework.fetch("name").length).to be <= 40
      framework.fetch("controls").each do |id, title|
        expect(id.to_s).to match(/\A(?:CC\d+\.\d+|164\.\d+(?:\([a-z0-9]+\))+)\z/)
        expect(title).to match(/\A[A-Z][a-z ]+\z/).and(satisfy { |text| text.split.size <= 6 })
      end
    end

    expect(document.fetch("rules").values).to all(be_an(Array).and(all(be_a(String))))
    expect(document.fetch("unmapped")).to all(match(/\A[a-z0-9._]+\z/))
  end

  it "covers the SOC 2 and HIPAA controls the assessment reports against" do
    expect(mapping.controls.keys).to contain_exactly(
      "CC6.1", "CC6.6", "CC7.1", "CC7.2", "CC8.1", "164.312(a)(1)", "164.312(b)", "164.312(c)(1)", "164.312(d)"
    )
  end

  it "uses every control it defines" do
    used = mapping.rule_ids.flat_map { |rule_id| mapping.for(rule_id).map(&:id) }

    expect(mapping.controls.keys - used).to be_empty
  end

  it "returns a rule's controls with their framework" do
    expect(mapping.for("governance.no_required_status_checks").map(&:as_json)).to eq(
      [ { "framework" => "soc2", "id" => "CC7.1", "title" => "Detection of configuration changes" },
        { "framework" => "soc2", "id" => "CC8.1", "title" => "Change management" } ]
    )
  end

  it "returns no controls for an unmapped or unknown rule" do
    expect(mapping.for("config.unparseable")).to be_empty
    expect(mapping.for("no.such_rule")).to be_empty
    expect(mapping.accounted_for?("no.such_rule")).to be(false)
  end

  describe "a malformed mapping" do
    let(:frameworks) { { "soc2" => { "name" => "SOC 2", "controls" => { "CC8.1" => "Change management" } } } }

    it "refuses a rule mapped to a control it does not define" do
      document = { "frameworks" => frameworks, "rules" => { "a.rule" => [ "CC9.9" ] }, "unmapped" => [] }

      expect { described_class.new(document) }
        .to raise_error(Varydn::Audit::Error, /maps a.rule to unknown controls CC9.9/)
    end

    it "refuses a rule both mapped and unmapped" do
      document = { "frameworks" => frameworks, "rules" => { "a.rule" => [ "CC8.1" ] }, "unmapped" => [ "a.rule" ] }

      expect { described_class.new(document) }.to raise_error(Varydn::Audit::Error, /maps and unmaps a.rule/)
    end

    it "refuses a control id defined by two frameworks" do
      twice = frameworks.merge("other" => frameworks.fetch("soc2"))

      expect { described_class.new("frameworks" => twice, "rules" => {}, "unmapped" => []) }
        .to raise_error(Varydn::Audit::Error, /defines CC8.1 more than once/)
    end
  end
end
