RSpec.describe Varydn::Audit::Github::Collection do
  let(:client) { Varydn::Audit::Github::Client.new(credential: github_credential, sleeper: ->(_seconds) {}) }

  it "names the repository, its visibility and default branch" do
    stub_github_fixture("unprotected")

    expect(described_class.new(client:, slug: "h0m1c1de/varydn-cipher-releases").as_json).to include(
      "status" => "evaluated", "repository" => "h0m1c1de/varydn-cipher-releases", "visibility" => "public",
      "default_branch" => "main"
    )
  end

  it "collects once" do
    stub_github_fixture("unprotected")
    collection = described_class.new(client:, slug: "h0m1c1de/varydn-cipher-releases")

    2.times { collection.as_json }

    expect(client.requests).to eq(3)
    expect(collection).to be_evaluated
  end

  it "is not evaluated when the token cannot see the repository" do
    stub_github_fixture("repository_hidden")
    collection = described_class.new(client:, slug: "acme/clinic")

    expect(collection.as_json).to include("status" => "not_evaluated",
                                          "reason" => a_string_including("not visible", "Metadata: read"))
    expect(collection).not_to be_evaluated
  end

  it "is not evaluated, with the reason, when GitHub cannot be reached" do
    stub_request(:get, github_url("repos/acme/clinic")).to_raise(SocketError.new("getaddrinfo failed"))

    expect(described_class.new(client:, slug: "acme/clinic").as_json)
      .to include("status" => "not_evaluated", "reason" => a_string_including("SocketError"))
  end

  it "is not evaluated, with GitHub's answer, on anything unexpected" do
    stub_github("repos/acme/clinic", status: 422, body: { "message" => "Validation Failed" })

    expect(described_class.new(client:, slug: "acme/clinic").as_json)
      .to include("status" => "not_evaluated",
                  "reason" => "GitHub answered 422 for repos/acme/clinic: Validation Failed")
  end

  describe ".skipped" do
    it "says why nothing was collected" do
      skipped = described_class.skipped("--no-github was given")

      expect(skipped.as_json).to eq("status" => "not_evaluated", "reason" => "--no-github was given")
      expect(skipped).not_to be_evaluated
      expect(skipped.close).to be_nil
    end
  end
end
