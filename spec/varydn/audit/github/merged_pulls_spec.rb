RSpec.describe Varydn::Audit::Github::MergedPulls do
  def history(name, cache: nil)
    fixture = stub_github_fixture(name)
    client = Varydn::Audit::Github::Client.new(credential: github_credential, cache:, per_page: fixture["per_page"],
                                               sleeper: ->(_seconds) {})
    [ described_class.new(client, fixture["repository"], "main", fixture_window(fixture)), client ]
  end

  def pages(fixture_name, kind)
    fixture = JSON.parse(GithubFixtures::FIXTURES.join("#{fixture_name}.json").read(encoding: Encoding::UTF_8))
    fixture["responses"].count { |url, _response| url.match?(kind) }
  end

  context "when every endpoint paginates (recorded one item per page)" do
    subject(:pulls) { merged.pulls }

    let(:merged) { history("merged_pulls_paginated").first }

    it "reads the newest merged pull requests up to --max-prs, leaving out one closed unmerged" do
      expect(pulls.map(&:number)).to eq([ 42_209, 42_204, 42_207, 42_199, 42_182, 42_120, 42_073 ])
      expect(merged.as_json).to include("count" => 7, "max_pulls" => 7, "reached_max_pulls" => true)
    end

    it "follows every page of every list" do
      expect(pages("merged_pulls_paginated", %r{/pulls\?})).to eq(8)
      expect(pages("merged_pulls_paginated", %r{/pulls/\d+/commits})).to be > pulls.size
      expect(pages("merged_pulls_paginated", %r{/pulls/\d+/files})).to be > pulls.size
      expect(pages("merged_pulls_paginated", %r{/pulls/\d+/reviews})).to be > pulls.size

      pull = pulls.find { |candidate| candidate.number == 42_120 }
      expect([ pull.commits.size, pull.files.size, pull.reviews.size ]).to eq([ 3, 6, 2 ])
    end

    it "makes exactly one request per page and no other" do
      merged, client = history("merged_pulls_paginated")
      merged.pulls

      # 8 list pages, then one request per page of reviews (9), commits (11) and files (14).
      expect(client.requests).to eq(42)
    end

    it "records who reviewed which commit, and each commit's people and trailers" do
      pull = pulls.find { |candidate| candidate.number == 42_120 }

      expect(pull).to have_attributes(author: "mjankowski", from_fork: true, head_ref: "i18n-tasks-recommended")
      expect(pull.reviews.map(&:state)).to all(be_a(String))
      expect(pull.reviews.map(&:commit_id)).to all(match(/\A\h{40}\z/))
      expect(pull.commits.map(&:sha)).to all(match(/\A\h{40}\z/))
      expect(pull.files.map(&:path)).to all(be_a(String))
    end

    it "tells a branch of the repository itself from a fork" do
      forks = pulls.to_h { |pull| [ pull.number, pull.head_repository ] }

      expect(forks[42_209]).to eq("mjankowski/mastodon")
      expect(pulls.reject(&:from_fork).map(&:head_repository).uniq).to eq([ "mastodon/mastodon" ])
    end

    it "answers a second run from the cache with no requests" do
      Dir.mktmpdir("varydn-audit-history") do |directory|
        cache = Varydn::Audit::Github::Cache.new(directory)
        history("merged_pulls_paginated", cache:).first.pulls

        warm, client = history("merged_pulls_paginated", cache: Varydn::Audit::Github::Cache.new(directory))
        expect(warm.pulls.size).to eq(7)
        expect(client.requests).to eq(0)
      end
    end
  end

  context "when the window ends before --max-prs is reached" do
    let(:fixture) do
      JSON.parse(GithubFixtures::FIXTURES.join("merged_pulls_by_date.json").read(encoding: Encoding::UTF_8))
    end

    it "stops at the first pull request last updated before the window, inside the first page" do
      merged, client = history("merged_pulls_by_date")
      since = Time.iso8601(fixture.dig("window", "since"))

      expect(merged.pulls.map { |pull| Time.iso8601(pull.merged_at) }).to all(be >= since)
      expect(merged.as_json).to include("reached_max_pulls" => false, "count" => 19)
      # One list page, three requests per pull request, and one second page of files.
      expect(client.requests).to eq(1 + (3 * 19) + 1)
    end

    it "finds the agent trailers commits carry" do
      merged, = history("merged_pulls_by_date")
      trailers = merged.pulls.flat_map(&:commits).flat_map(&:trailers)

      expect(trailers).to include("key" => "Co-Authored-By", "value" => "Claude Opus 5.5 <noreply@anthropic.com>")
    end
  end

  describe "the window" do
    let(:client) { Varydn::Audit::Github::Client.new(credential: github_credential, sleeper: ->(_seconds) {}) }
    let(:window) { Varydn::Audit::Github::Window.new(since: Time.utc(2026, 12, 1), max_pulls: 10) }
    let(:list_query) do
      { "base" => "main", "direction" => "desc", "per_page" => 100, "sort" => "updated", "state" => "closed" }
    end

    def pull_item(number, merged_at:, updated_at:)
      { "number" => number, "merged_at" => merged_at, "updated_at" => updated_at, "user" => { "login" => "dev" },
        "head" => { "ref" => "topic", "sha" => "a" * 40, "repo" => { "full_name" => "acme/shop" } } }
    end

    def stub_details(number, files: [])
      %w[reviews commits].each do |kind|
        stub_github("repos/acme/shop/pulls/#{number}/#{kind}", query: { "per_page" => 100 }, body: [])
      end
      stub_github("repos/acme/shop/pulls/#{number}/files", query: { "per_page" => 100 }, body: files)
    end

    it "leaves out a pull request merged before the window but updated inside it" do
      stub_github("repos/acme/shop/pulls", query: list_query, body: [
                    pull_item(3, merged_at: "2026-12-05T00:00:00Z", updated_at: "2026-12-06T00:00:00Z"),
                    pull_item(2, merged_at: "2026-11-20T00:00:00Z", updated_at: "2026-12-04T00:00:00Z"),
                    pull_item(1, merged_at: nil, updated_at: "2026-12-03T00:00:00Z")
                  ])
      stub_details(3)

      expect(described_class.new(client, "acme/shop", "main", window).pulls.map(&:number)).to eq([ 3 ])
    end

    it "records a deleted author and a deleted fork" do
      item = pull_item(4, merged_at: "2026-12-05T00:00:00Z", updated_at: "2026-12-05T00:00:00Z")
             .merge("user" => nil, "head" => { "ref" => "topic", "sha" => "b" * 40, "repo" => nil })
      stub_github("repos/acme/shop/pulls", query: list_query, body: [ item ])
      stub_details(4)

      pull = described_class.new(client, "acme/shop", "main", window).pulls.first

      expect(pull).to have_attributes(author: "ghost", head_repository: nil, from_fork: true)
    end

    it "flags a pull request at GitHub's changed-files limit as truncated" do
      files = Array.new(100) { |index| { "filename" => "app/models/model_#{index}.rb", "status" => "modified" } }
      stub_github("repos/acme/shop/pulls", query: list_query, body: [
                    pull_item(5, merged_at: "2026-12-05T00:00:00Z", updated_at: "2026-12-05T00:00:00Z")
                  ])
      stub_details(5, files:)
      stub_const("#{described_class}::FILES_LIMIT", 100)

      json = described_class.new(client, "acme/shop", "main", window).as_json["pulls"].first

      expect(json).to include("files_truncated" => true, "commits_truncated" => false)
    end

    it "keeps a renamed file's previous path" do
      stub_github("repos/acme/shop/pulls", query: list_query, body: [
                    pull_item(6, merged_at: "2026-12-05T00:00:00Z", updated_at: "2026-12-05T00:00:00Z")
                  ])
      stub_details(6, files: [ { "filename" => "app/models/patient.rb", "status" => "renamed",
                                 "previous_filename" => "app/models/person.rb" } ])

      json = described_class.new(client, "acme/shop", "main", window).as_json["pulls"].first

      expect(json["files"]).to eq([ { "path" => "app/models/patient.rb", "status" => "renamed",
                                      "previous_path" => "app/models/person.rb" } ])
    end
  end

  it "leaves branch protection standing when the history cannot be read" do
    fixture = stub_github_fixture("protected")
    stub_github("repos/acme/clinic/pulls", query: { "base" => "main", "direction" => "desc", "per_page" => 100,
                                                    "sort" => "updated", "state" => "closed" },
                                           status: 403, body: { "message" => "Resource not accessible" })
    collection = Varydn::Audit::Github::Collection.new(client: fixture_client(fixture), slug: "acme/clinic",
                                                       window: fixture_window(fixture))

    expect(collection.as_json["branch_protection"]["status"]).to eq("protected")
    expect(collection.as_json["merged_pulls"]).to include("status" => "not_evaluated",
                                                          "reason" => a_string_including("403"))
    expect(collection.merged_pulls).to eq([])
  end
end
