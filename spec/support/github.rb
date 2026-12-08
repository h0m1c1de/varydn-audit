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
    fixture = JSON.parse(FIXTURES.join("#{name}.json").read(encoding: Encoding::UTF_8))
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

  # A recorded fixture replays only under the page size and window it was
  # recorded with: any other asks for pages that were never recorded.
  def fixture_client(fixture)
    Varydn::Audit::Github::Client.new(credential: github_credential, per_page: fixture.fetch("per_page", 100),
                                      sleeper: ->(_seconds) {})
  end

  def fixture_window(fixture)
    recorded = fixture["window"]
    return Varydn::Audit::Github::Window.parse(now: Time.iso8601(fixture["recorded_at"])) unless recorded

    Varydn::Audit::Github::Window.new(since: Time.iso8601(recorded["since"]), max_pulls: recorded["max_pulls"])
  end

  def fixture_arguments(fixture)
    window = fixture_window(fixture)
    [ "--github", fixture["repository"], "--since", window.since.iso8601, "--max-prs", window.max_pulls.to_s ]
  end

  # The collection a fixture was recorded from, and the client replaying it.
  def fixture_collection(name)
    fixture = stub_github_fixture(name)
    client = fixture_client(fixture)
    [ Varydn::Audit::Github::Collection.new(client:, slug: fixture["repository"], window: fixture_window(fixture)),
      client ]
  end
end

RSpec.configure { |config| config.include GithubFixtures }

module PullRequestHelpers
  def build_commit(sha: "c0ffee1#{"0" * 33}", author: "dev", author_type: "User", committer: "web-flow",
                   committer_type: "User", trailers: [])
    Varydn::Audit::Github::Commit.new(
      sha:, author:, author_type:, author_name: author, committer:, committer_type:, committer_name: committer,
      authored_at: "2026-12-01T00:00:00Z", committed_at: "2026-12-01T00:00:00Z", verified: false, trailers:
    )
  end

  def build_review(reviewer:, state: "APPROVED", reviewer_type: "User", commit_id: "c0ffee1#{"0" * 33}",
                   submitted_at: "2026-12-01T01:00:00Z", id: 1)
    Varydn::Audit::Github::Review.new(id:, reviewer:, reviewer_type:, state:, commit_id:, submitted_at:)
  end

  def build_pull(number: 1, author: "dev", author_type: "User", head_ref: "topic", body: "", commits: [ build_commit ],
                 reviews: [], files: [], head_sha: nil)
    Varydn::Audit::Github::PullRequest.new(
      number:, title: "Change #{number}", body:, author:, author_type:, head_ref:, head_repository: "acme/shop",
      from_fork: false, head_sha: head_sha || commits.last&.sha, created_at: "2026-12-01T00:00:00Z",
      merged_at: "2026-12-02T00:00:00Z", reviews:, commits:,
      files: files.map { |path| Varydn::Audit::Github::ChangedFile.new(path:, status: "modified", previous_path: nil) }
    )
  end
end

RSpec.configure { |config| config.include PullRequestHelpers }
