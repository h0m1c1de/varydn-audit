RSpec.describe Varydn::Audit::Severity do
  describe ".at_least?" do
    it "orders levels from low to critical" do
      described_class::LEVELS.each_cons(2) do |lower, higher|
        expect(described_class.at_least?(higher, lower)).to be(true)
        expect(described_class.at_least?(lower, higher)).to be(false)
      end
    end

    it "treats a level as meeting its own threshold" do
      expect(described_class.at_least?("medium", "medium")).to be(true)
    end

    it "accepts symbols" do
      expect(described_class.at_least?(:critical, :high)).to be(true)
    end

    it "raises on an unknown level rather than ranking it" do
      expect { described_class.at_least?("severe", "low") }.to raise_error(ArgumentError, 'unknown severity: "severe"')
    end
  end

  describe ".valid?" do
    it "accepts each level and rejects anything else" do
      expect(described_class::LEVELS).to all(satisfy { |level| described_class.valid?(level) })
      expect(described_class.valid?("severe")).to be(false)
      expect(described_class.valid?(nil)).to be(false)
    end
  end
end

RSpec.describe "Varydn::Audit::Severity compatibility" do
  it "uses exactly the console's closed severity vocabulary" do
    expect(Varydn::Audit::Severity::LEVELS).to eq(%w[low medium high critical])
  end
end
