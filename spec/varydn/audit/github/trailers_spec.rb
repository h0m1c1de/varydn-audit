RSpec.describe Varydn::Audit::Github::Trailers do
  it "reads every trailer in the last paragraph" do
    message = "Fix the thing\n\nLonger body.\n\n" \
              "Co-authored-by: Claude <noreply@anthropic.com>\nSigned-off-by: Dev <dev@acme.test>\n"

    expect(described_class.parse(message)).to eq(
      [ { "key" => "Co-authored-by", "value" => "Claude <noreply@anthropic.com>" },
        { "key" => "Signed-off-by", "value" => "Dev <dev@acme.test>" } ]
    )
  end

  it "reads CRLF messages" do
    expect(described_class.parse("Subject\r\n\r\nCo-authored-by: Bot <bot@acme.test>\r\n"))
      .to eq([ { "key" => "Co-authored-by", "value" => "Bot <bot@acme.test>" } ])
  end

  it "does not take a subject line for a trailer" do
    expect(described_class.parse("Fix: handle nil")).to eq([])
  end

  it "does not take prose that happens to hold a colon" do
    expect(described_class.parse("Subject\n\nNote: this is prose\nand it keeps going")).to eq([])
  end

  it "ignores trailers that are not in the last paragraph" do
    expect(described_class.parse("Subject\n\nCo-authored-by: Bot <b@acme.test>\n\nMore prose here.")).to eq([])
  end

  it "answers empty for an empty or missing message" do
    expect(described_class.parse(nil)).to eq([])
    expect(described_class.parse("")).to eq([])
  end
end
