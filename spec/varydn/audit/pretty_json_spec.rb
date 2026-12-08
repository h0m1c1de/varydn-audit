RSpec.describe Varydn::Audit::PrettyJson do
  it "lays JSON out as pretty_generate does on a current json gem" do
    value = { "a" => [], "b" => {}, "c" => [ 1, "x\n\"y\"", nil, true, { "d" => [ 2.5 ] } ], "é" => "naïve" }

    expect(described_class.generate(value)).to eq(<<~JSON.chomp)
      {
        "a": [],
        "b": {},
        "c": [
          1,
          "x\\n\\"y\\"",
          null,
          true,
          {
            "d": [
              2.5
            ]
          }
        ],
        "é": "naïve"
      }
    JSON
  end

  it "reads back to the same value" do
    value = { "nested" => [ { "deep" => [ [], {}, "" ] } ] }

    expect(JSON.parse(described_class.generate(value))).to eq(value)
  end
end
