RSpec.describe Varydn::Audit::Github::Window do
  let(:now) { Time.utc(2026, 12, 8, 15, 30) }

  it "defaults to 90 days and 200 pull requests" do
    window = described_class.parse(now:)

    expect(window.since).to eq(Time.utc(2026, 9, 9, 15, 30))
    expect(window.max_pulls).to eq(200)
  end

  it "takes a number of days, a date or a time" do
    expect(described_class.parse(since: "7", now:).since).to eq(Time.utc(2026, 12, 1, 15, 30))
    expect(described_class.parse(since: "2026-11-01", now:).since).to eq(Time.utc(2026, 11, 1))
    expect(described_class.parse(since: "2026-11-01T08:00:00+02:00", now:).since).to eq(Time.utc(2026, 11, 1, 6))
  end

  it "refuses anything else, naming the flag" do
    [ "last month", "2026-13-01", "-5", "2026-11-01Tnoon" ].each do |since|
      expect { described_class.parse(since:, now:) }.to raise_error(Varydn::Audit::Github::Error, /--since/)
    end
  end

  it "refuses a maximum below one" do
    expect { described_class.parse(max_pulls: 0, now:) }.to raise_error(Varydn::Audit::Github::Error, /--max-prs/)
  end

  it "covers a timestamp at or after its start, and never a missing one" do
    window = described_class.new(since: Time.utc(2026, 12, 1), max_pulls: 5)

    expect(window.cover?("2026-12-01T00:00:00Z")).to be(true)
    expect(window.cover?("2026-11-30T23:59:59Z")).to be(false)
    expect(window.cover?(nil)).to be(false)
  end
end
