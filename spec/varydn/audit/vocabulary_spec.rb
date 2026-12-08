RSpec.describe Varydn::Audit::Vocabulary do
  subject(:vocabulary) { described_class.default }

  def term(name) = vocabulary.match(name)&.term

  it "matches every name of every term to that term, so no earlier term shadows a later one" do
    shadowed = vocabulary.terms.flat_map do |entry|
      names = entry.names.map { |tokens| tokens.join("_") }
      names.reject { |name| term(name) == entry.id }.map { |name| [ entry.id, name, term(name) ] }
    end

    expect(shadowed).to be_empty
  end

  it "matches whole tokens only" do
    expect(%w[assn ssnumber emailer zipper dobby pants].map { |name| term(name) }).to all(be_nil)
  end

  it "finds a name anywhere among a column's tokens, in snake or camel case" do
    expect(term("patient_ssn_last4")).to eq("ssn")
    expect(term("primaryEmailAddress")).to eq("email")
    expect(term("HomeAddressLine1")).to eq("address")
  end

  it "takes ambiguous short names only at the end" do
    expect(term("billing_zip")).to eq("zip")
    expect(term("zip_file")).to be_nil
    expect(term("last_sign_in_ip")).to eq("ip")
    expect(term("ip_whitelist")).to be_nil
    expect(term("pan_zoom")).to be_nil
  end

  it "leaves out columns recording a fact about a value, but not a value spelled with the same word" do
    expect(%w[email_verified_at allergies_count phone_confirmed ssn_required].map { |name| term(name) }).to all(be_nil)
    expect(term("born_on")).to eq("date_of_birth")
  end

  it "carries the category and label" do
    expect(vocabulary.match("iban")).to have_attributes(category: "pci", label: "Bank account number")
    expect(vocabulary.version).to eq(1)
  end

  it "refuses a term with an unknown category or position" do
    document = { "version" => 1, "categories" => { "pii" => "Personal" }, "fact_suffixes" => [] }

    expect do
      described_class.new(document.merge("terms" => { "x" => { "category" => "nope", "label" => "X",
                                                               "names" => [ "x" ] } }))
    end
      .to raise_error(Varydn::Audit::Error, /unknown category nope/)
    expect do
      described_class.new(document.merge("terms" => { "x" => { "category" => "pii", "label" => "X", "names" => [ "x" ],
                                                               "position" => "start" } }))
    end.to raise_error(Varydn::Audit::Error, /unknown position start/)
  end
end
