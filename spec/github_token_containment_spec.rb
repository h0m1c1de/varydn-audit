# The T11 acceptance gate: the token reaches GitHub's Authorization header and
# nothing else. A full collection writes the report and the response cache;
# the token must be absent from every file, stdout and stderr, on success, on
# a server error, and when the connection itself fails with the token in the
# exception's message.
RSpec.describe "GitHub token containment" do
  let(:token) { GithubHelpers::GITHUB_TOKEN }
  let(:stdout) { StringIO.new }
  let(:stderr) { StringIO.new }

  around do |example|
    Dir.mktmpdir("varydn-audit-token") do |directory|
      @root = Pathname(directory)
      @root.join("CLAUDE.md").write("# Rules\n")
      example.run
    end
  end

  before do
    allow(Varydn::Audit::Github::Credential).to receive(:resolve).and_return(github_credential)
    allow_any_instance_of(Varydn::Audit::Github::Client).to receive(:sleep)
  end

  def assess
    Varydn::Audit::CLI.new([ "assess", @root.to_s, "--github", "acme/clinic", "--output", @root.join("out").to_s ],
                           stdout:, stderr:).call
  end

  def everything_written
    files = @root.join("out").glob("**/*", File::FNM_DOTMATCH).select(&:file?)
    expect(files).not_to be_empty
    files.map(&:read).push(stdout.string, stderr.string)
  end

  def expect_token_absent
    everything_written.each { |written| expect(written).not_to include(token) }
  end

  it "keeps the token out of a full collection" do
    stub_github_fixture("protected")

    assess

    expect(a_request(:get, /api\.github\.com/).with(headers: { "Authorization" => "Bearer #{token}" }))
      .to have_been_made.times(6)
    expect(JSON.parse(@root.join("out/report.json").read)["github"]["status"]).to eq("evaluated")
    expect_token_absent
  end

  it "keeps the token out when GitHub answers 500 and echoes it" do
    stub_request(:get, github_url("repos/acme/clinic")).to_return(status: 500, body: JSON.generate("message" => token))

    assess

    expect(stderr.string).to include("GitHub not evaluated")
    expect_token_absent
  end

  it "keeps the token out when the request raises with the token in its message" do
    stub_request(:get, github_url("repos/acme/clinic"))
      .to_raise(OpenSSL::SSL::SSLError.new("handshake failed, Authorization: Bearer #{token}"))

    assess

    expect(stderr.string).to include("OpenSSL::SSL::SSLError", "[REDACTED]")
    expect_token_absent
  end
end
