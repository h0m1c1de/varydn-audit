module GithubHelpers
  GITHUB_TOKEN = "ghp_Spec9TokenR8zQm2Lx9vTn4Kp7Wd1Yc6Hb3J".freeze

  def github_credential
    Varydn::Audit::Github::Credential.new(GITHUB_TOKEN)
  end

  def github_url(path, query = {})
    url = "https://api.github.com/#{path.delete_prefix("/")}"
    query.empty? ? url : "#{url}?#{URI.encode_www_form(query.sort.to_h)}"
  end

  def stub_github(path, body: {}, status: 200, headers: {}, query: {})
    stub_request(:get, github_url(path, query)).to_return(
      status:, body: body.is_a?(String) ? body : JSON.generate(body),
      headers: { "Content-Type" => "application/json" }.merge(headers)
    )
  end

  def next_page_link(path, query)
    { "Link" => %(<#{github_url(path, query)}>; rel="next", <#{github_url(path, query)}>; rel="last") }
  end
end

RSpec.configure { |config| config.include GithubHelpers }

module GithubFixtures
  FIXTURES = Pathname(__dir__).join("../fixtures/github")

  # Stubs every response a recorded collection made, and only those: a
  # request the recording did not make fails under WebMock.
  def stub_github_fixture(name)
    fixture = JSON.parse(FIXTURES.join("#{name}.json").read)
    fixture.fetch("responses").each do |url, response|
      body = response["body"].is_a?(String) ? response["body"] : JSON.generate(response["body"])
      stub_request(:get, url).to_return(status: response["status"], body:, headers: fixture_headers(response))
    end
    fixture
  end

  def fixture_headers(response)
    {
      "Content-Type" => "application/json",
      "Link" => (%(<#{response["next_url"]}>; rel="next") if response["next_url"]),
      "X-Accepted-GitHub-Permissions" => response["accepted_permissions"]
    }.compact
  end
end

RSpec.configure { |config| config.include GithubFixtures }
