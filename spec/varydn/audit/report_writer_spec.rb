RSpec.describe Varydn::Audit::ReportWriter do
  let(:report) do
    Varydn::Audit::Report.new(root: "/r", findings: [ build_finding ], started_at: Time.utc(2026, 1, 1),
                              finished_at: Time.utc(2026, 1, 1))
  end

  around do |example|
    Dir.mktmpdir("varydn-audit-writer") do |directory|
      @directory = Pathname(directory)
      example.run
    end
  end

  attr_reader :directory

  it "writes the JSON, markdown and HTML reports readable only by the operator" do
    json, markdown, html = described_class.new(directory).write(report)

    expect([ json, markdown, html ]).to eq(%w[report.json report.md report.html].map { |name| directory.join(name) })
    expect(File.read(json)).to eq(report.to_json)
    expect(File.read(markdown)).to eq(Varydn::Audit::MarkdownReport.new(report).render)
    expect(File.read(html)).to eq(Varydn::Audit::HtmlReport.new(report).render)
    expect([ json, markdown, html ].map { |path| File.stat(path).mode & 0o777 }).to eq([ 0o600 ] * 3)
  end

  it "replaces an existing report and tightens its mode" do
    target = directory.join("report.json")
    File.write(target, "stale")
    File.chmod(0o644, target)

    described_class.new(directory).write(report)

    expect(File.read(target)).to eq(report.to_json)
    expect(File.stat(target).mode & 0o777).to eq(0o600)
  end

  it "leaves no staging files behind" do
    described_class.new(directory).write(report)

    expect(directory.children.map { |child| child.basename.to_s }.sort).to eq(%w[report.html report.json report.md])
  end

  it "removes the staging file when the rename fails" do
    allow(File).to receive(:rename).and_raise(Errno::EACCES, "rename")

    expect { described_class.new(directory).write(report) }
      .to raise_error(Varydn::Audit::Error, /could not write the report to .*Permission denied - rename/)
    expect(directory.children).to be_empty
  end

  it "refuses a path that exists as a file" do
    path = directory.join("taken")
    File.write(path, "")

    expect do
      described_class.new(path).write(report)
    end.to raise_error(Varydn::Audit::Error, /could not write the report/)
  end
end
