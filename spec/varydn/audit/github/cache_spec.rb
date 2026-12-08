RSpec.describe Varydn::Audit::Github::Cache do
  around do |example|
    Dir.mktmpdir("varydn-audit-cache") do |directory|
      @output = Pathname(directory)
      example.run
    end
  end

  def client(refresh: false)
    Varydn::Audit::Github::Client.new(credential: github_credential, cache: described_class.new(@output, refresh:),
                                      sleeper: ->(_seconds) {})
  end

  let(:cache_directory) { @output.join(".varydn-audit/cache") }

  it "answers a second run from disk with no requests" do
    stub_github("repos/acme/shop", body: { "default_branch" => "main" })
    path = "repos/acme/shop/pulls"
    stub_github(path, query: { "per_page" => 100 }, body: [ { "number" => 1 } ],
                      headers: next_page_link(path, "page" => 2, "per_page" => 100))
    stub_github(path, query: { "page" => 2, "per_page" => 100 }, body: [ { "number" => 2 } ])
    first = client
    first.get("repos/acme/shop")
    first.paginate(path).to_a

    second = client
    expect(second.get("repos/acme/shop")).to eq("default_branch" => "main")
    expect(second.paginate(path).map { |pull| pull["number"] }.to_a).to eq([ 1, 2 ])
    expect(second.requests).to eq(0)
  end

  it "asks again with refresh and stores the new answer" do
    stub_request(:get, github_url("repos/acme/shop"))
      .to_return({ status: 200,
                   body: '{"default_branch":"main"}' }, { status: 200, body: '{"default_branch":"trunk"}' })
    client.get("repos/acme/shop")

    refreshed = client(refresh: true)
    expect(refreshed.get("repos/acme/shop")).to eq("default_branch" => "trunk")
    expect(refreshed.requests).to eq(1)
    expect(client.get("repos/acme/shop")).to eq("default_branch" => "trunk")
  end

  it "keeps a not readable answer but never a server error" do
    stub_github("repos/acme/shop/branches/main/protection", status: 404, body: { "message" => "Branch not protected" })
    stub_request(:get, github_url("repos/acme/shop")).to_return(status: 500).times(4).then.to_return(body: "{}")

    expect { client.get("repos/acme/shop/branches/main/protection") }.to raise_error(Varydn::Audit::Github::HTTPError)
    expect { client.get("repos/acme/shop") }.to raise_error(Varydn::Audit::Github::HTTPError, /500/)

    warm = client
    expect { warm.get("repos/acme/shop/branches/main/protection") }
      .to raise_error(Varydn::Audit::Github::HTTPError, /Branch not protected/)
    expect(warm.get("repos/acme/shop")).to eq({})
    expect(warm.requests).to eq(1)
  end

  it "is readable only by the operator and holds no token" do
    stub_github("repos/acme/shop", body: { "default_branch" => "main" })
    @output.join(".varydn-audit").mkpath
    File.chmod(0o755, @output.join(".varydn-audit"))
    client.get("repos/acme/shop")

    expect(File.stat(@output.join(".varydn-audit")).mode & 0o777).to eq(0o700)
    expect(File.stat(cache_directory).mode & 0o777).to eq(0o700)
    files = cache_directory.children
    expect(files.size).to eq(1)
    expect(files.map { |file| File.stat(file).mode & 0o777 }).to all(eq(0o600))
    expect(files.first.read).not_to include(GithubHelpers::GITHUB_TOKEN)
  end

  it "stores a body that arrives as bytes with non-ASCII text in it" do
    stub_request(:get, github_url("repos/acme/shop")).to_return(body: JSON.generate("title" => "Café ✓").b)

    expect(client.get("repos/acme/shop")).to eq("title" => "Café ✓")
    expect(client.get("repos/acme/shop")).to eq("title" => "Café ✓")
  end

  it "reads stored text as UTF-8 whatever the locale" do
    stub_github("repos/acme/shop", body: { "description" => "Café ünïcode ✓" })
    client.get("repos/acme/shop")

    previous = Encoding.default_external
    Encoding.default_external = Encoding::US_ASCII
    warm = client
    expect(warm.get("repos/acme/shop")).to eq("description" => "Café ünïcode ✓")
    expect(warm.requests).to eq(0)
  ensure
    Encoding.default_external = previous
  end

  it "asks again when a stored answer is unreadable" do
    stub_github("repos/acme/shop", body: { "default_branch" => "main" })
    client.get("repos/acme/shop")
    cache_directory.children.first.write("{not json")

    fresh = client
    expect(fresh.get("repos/acme/shop")).to eq("default_branch" => "main")
    expect(fresh.requests).to eq(1)
  end

  it "reports a cache it cannot write" do
    stub_github("repos/acme/shop", body: {})
    @output.join(".varydn-audit").write("a file where the directory should be")

    expect do
      client.get("repos/acme/shop")
    end.to raise_error(Varydn::Audit::Github::Error, /could not write the GitHub cache/)
  end
end
