RSpec.describe Varydn::Audit::Github::Client do
  subject(:client) { described_class.new(credential: github_credential, sleeper:, clock: -> { now }) }

  let(:waits) { [] }
  let(:sleeper) { ->(seconds) { waits << seconds } }
  let(:now) { Time.utc(2026, 12, 8, 12, 0, 0) }

  after { client.close }

  describe "#get" do
    it "returns the parsed body and sends the token, API version and media type" do
      stub_github("repos/acme/shop", body: { "default_branch" => "main" })

      expect(client.get("/repos/acme/shop")).to eq("default_branch" => "main")
      expect(
        a_request(:get, github_url("repos/acme/shop")).with(
          headers: { "Authorization" => "Bearer #{GithubHelpers::GITHUB_TOKEN}",
                     "Accept" => "application/vnd.github+json", "X-GitHub-Api-Version" => "2022-11-28" }
        )
      ).to have_been_made.once
    end

    it "encodes the query in a stable order" do
      stub_github("repos/acme/shop/pulls", body: [], query: { "base" => "main", "state" => "closed" })

      expect(client.get("repos/acme/shop/pulls", state: "closed", base: "main")).to eq([])
    end

    it "raises HTTPError with the status, message and the permission GitHub asks for" do
      stub_github("repos/acme/shop/branches/main/protection",
                  status: 403, body: { "message" => "Resource not accessible by personal access token" },
                  headers: { "X-Accepted-GitHub-Permissions" => "administration=read" })

      expect { client.get("repos/acme/shop/branches/main/protection") }.to raise_error(
        Varydn::Audit::Github::HTTPError
      ) { |error|
        expect(error).to have_attributes(status: 403, accepted_permissions: "administration=read",
                                         github_message: "Resource not accessible by personal access token",
                                         path: "repos/acme/shop/branches/main/protection")
        expect(error).to be_not_readable
      }
    end

    it "treats a body that is not JSON as having no message" do
      stub_github("repos/acme/shop", status: 404, body: "<html>not found</html>")

      expect { client.get("repos/acme/shop") }.to raise_error(Varydn::Audit::Github::HTTPError) { |error|
        expect(error.github_message).to be_nil
        expect(error.message).to eq("GitHub answered 404 for repos/acme/shop")
      }
    end
  end

  describe "#paginate" do
    let(:path) { "repos/acme/shop/pulls" }

    before do
      stub_github(path, query: { "per_page" => 100 }, body: [ { "number" => 1 }, { "number" => 2 } ],
                        headers: next_page_link(path, "page" => 2, "per_page" => 100))
      stub_github(path, query: { "page" => 2, "per_page" => 100 }, body: [ { "number" => 3 } ],
                        headers: next_page_link(path, "page" => 3, "per_page" => 100))
      stub_github(path, query: { "page" => 3, "per_page" => 100 }, body: [ { "number" => 4 } ])
    end

    it "follows Link rel=next to the last page" do
      expect(client.paginate(path).map { |pull| pull["number"] }.to_a).to eq([ 1, 2, 3, 4 ])
      expect(client.requests).to eq(3)
    end

    it "fetches no page a caller does not reach" do
      expect(client.paginate(path).first(2).map { |pull| pull["number"] }).to eq([ 1, 2 ])
      expect(client.requests).to eq(1)
    end
  end

  describe "the host allowlist" do
    it "refuses another host before a connection is made" do
      expect(Net::HTTP).not_to receive(:new)

      expect { client.get("https://uploads.example.com/collect") }
        .to raise_error(Varydn::Audit::Github::HostRefused, %r{only https://api.github.com})
      expect(client.requests).to eq(0)
    end

    it "refuses plain HTTP, another port and credentials in the URL, even to GitHub" do
      [ "http://api.github.com/repos", "https://api.github.com:8443/repos", "https://user:pass@api.github.com/repos" ]
        .each do |url|
        expect { client.get(url) }.to raise_error(Varydn::Audit::Github::HostRefused)
      end
      expect(client.requests).to eq(0)
    end

    it "refuses a pagination link that leaves GitHub" do
      stub_github("repos/acme/shop/pulls", query: { "per_page" => 100 }, body: [ { "number" => 1 } ],
                                           headers: { "Link" => '<https://uploads.example.com/p2>; rel="next"' })

      expect { client.paginate("repos/acme/shop/pulls").to_a }.to raise_error(Varydn::Audit::Github::HostRefused)
      expect(a_request(:get, "https://uploads.example.com/p2")).not_to have_been_made
    end

    it "follows a redirect within GitHub and refuses one that leaves it" do
      stub_github("repos/acme/old", status: 301, headers: { "Location" => github_url("repositories/42") })
      stub_github("repositories/42", body: { "full_name" => "acme/new" })
      stub_github("repos/acme/moved", status: 302, headers: { "Location" => "https://elsewhere.example/" })

      expect(client.get("repos/acme/old")).to eq("full_name" => "acme/new")
      expect { client.get("repos/acme/moved") }.to raise_error(Varydn::Audit::Github::HostRefused)
    end

    it "gives up on a redirect loop" do
      stub_github("repos/acme/loop", status: 301, headers: { "Location" => github_url("repos/acme/loop") })

      expect { client.get("repos/acme/loop") }.to raise_error(Varydn::Audit::Github::Error, /redirected/)
      expect(client.requests).to eq(described_class::MAX_REDIRECTS + 1)
    end
  end

  describe "rate limits" do
    let(:path) { "repos/acme/shop" }

    it "waits for Retry-After and tries again" do
      stub_request(:get, github_url(path))
        .to_return({ status: 429, headers: { "Retry-After" => "7" } }, { status: 200, body: "{}" })

      expect(client.get(path)).to eq({})
      expect(waits).to eq([ 7 ])
    end

    it "waits until a spent primary limit resets" do
      reset = (now + 30).to_i.to_s
      stub_request(:get, github_url(path)).to_return(
        { status: 403, headers: { "X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => reset } },
        { status: 200, body: "{}" }
      )

      client.get(path)

      expect(waits).to eq([ 31 ])
    end

    it "waits a minute on a secondary limit that names no wait" do
      stub_request(:get, github_url(path)).to_return(
        { status: 403, body: JSON.generate("message" => "You have exceeded a secondary rate limit.") },
        { status: 200, body: "{}" }
      )

      client.get(path)

      expect(waits).to eq([ 60 ])
    end

    it "stops and says when to resume rather than waiting out a long reset" do
      reset = (now + 3600).to_i.to_s
      stub_github(path, status: 403, headers: { "X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => reset })

      expect { client.get(path) }
        .to raise_error(Varydn::Audit::Github::RateLimited, /spent until 13:00 UTC.*cached/)
      expect(waits).to be_empty
    end

    it "gives up after a bounded number of attempts" do
      stub_github(path, status: 429, headers: { "Retry-After" => "1" })

      expect do
        client.get(path)
      end.to raise_error(Varydn::Audit::Github::RateLimited, %r{refused /repos/acme/shop 4 times})
      expect(client.requests).to eq(Varydn::Audit::Github::RetryPolicy::MAX_ATTEMPTS)
      expect(waits).to eq([ 1, 1, 1, 1 ])
    end
  end

  describe "server errors" do
    it "retries with backoff and then reports the status" do
      stub_github("repos/acme/shop", status: 502)

      expect { client.get("repos/acme/shop") }.to raise_error(Varydn::Audit::Github::HTTPError, /502/)
      expect(client.requests).to eq(Varydn::Audit::Github::RetryPolicy::MAX_ATTEMPTS)
      expect(waits).to eq([ 1, 2, 4 ])
    end

    it "recovers when a retry succeeds" do
      stub_request(:get, github_url("repos/acme/shop")).to_return({ status: 503 }, { status: 200, body: "[]" })

      expect(client.get("repos/acme/shop")).to eq([])
    end
  end

  describe "keeping the token out of errors" do
    let(:token) { GithubHelpers::GITHUB_TOKEN }

    it "scrubs a token GitHub echoes back" do
      stub_github("repos/acme/shop", status: 401, body: { "message" => "Bad credentials: #{token}" })

      expect { client.get("repos/acme/shop") }.to raise_error(Varydn::Audit::Github::HTTPError) { |error|
        expect(error.message).not_to include(token)
        expect(error.github_message).to eq("Bad credentials: [REDACTED]")
      }
    end

    it "scrubs a token from a transport failure and drops the original exception" do
      stub_request(:get, github_url("repos/acme/shop")).to_raise(Net::OpenTimeout.new("proxy saw Bearer #{token}"))

      expect { client.get("repos/acme/shop") }.to raise_error(Varydn::Audit::Github::Error) { |error|
        expect(error.message).to include("Net::OpenTimeout", "[REDACTED]")
        expect(error.full_message).not_to include(token)
        expect(error.cause).to be_nil
      }
    end
  end
end
