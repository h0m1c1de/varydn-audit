RSpec.describe Varydn::Audit::Github::Response do
  def http_response(body, headers = {})
    Net::HTTPOK.new("1.1", "200", "OK").tap do |response|
      response.instance_variable_set(:@read, true)
      response.instance_variable_set(:@body, body)
      headers.each { |name, value| response[name] = value }
    end
  end

  describe ".from_http" do
    # json 3 refuses to generate from a binary string, so a body left as
    # bytes would crash the cache the first time GitHub sent an accent.
    it "labels the body UTF-8, as GitHub sends it" do
      body = described_class.from_http(http_response("Café ✓".b)).body

      expect(body.encoding).to eq(Encoding::UTF_8)
      expect(body).to eq("Café ✓")
    end

    it "replaces bytes that are not UTF-8 rather than failing later" do
      expect(described_class.from_http(http_response("ok \xFF".b)).body).to eq("ok �")
    end

    it "keeps the next page link, accepted permissions and rate limit headers" do
      headers = { "Link" => '<https://api.github.com/x?page=2>; rel="next"',
                  "X-Accepted-GitHub-Permissions" => "contents=read", "X-RateLimit-Remaining" => "10" }
      response = described_class.from_http(http_response("[]", headers))

      expect(response).to have_attributes(next_url: "https://api.github.com/x?page=2",
                                          accepted_permissions: "contents=read",
                                          rate_limit: { "remaining" => "10" })
    end
  end
end
