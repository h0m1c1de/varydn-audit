RSpec.describe Varydn::Audit::Github::BranchProtection do
  let(:client) { Varydn::Audit::Github::Client.new(credential: github_credential, sleeper: ->(_seconds) {}) }

  def protection(fixture)
    slug = stub_github_fixture(fixture).fetch("repository")
    Varydn::Audit::Github::Collection.new(client:, slug:).as_json.fetch("branch_protection")
  end

  context "with classic protection and rulesets on the same branch" do
    subject(:result) { protection("protected") }

    it "merges them into the strictest effective view, leaving out an evaluate-only ruleset" do
      expect(result).to include("status" => "protected", "complete" => true, "not_readable" => [])
      expect(result["effective"]).to eq(
        "pull_request" => true, "required_approvals" => 2, "code_owner_review" => true,
        "dismiss_stale_reviews" => true, "last_push_approval" => true,
        "status_checks" => [ "ci/rspec", "ci/rubocop", "security/brakeman" ], "strict_status_checks" => true,
        "sources" => [ "classic", "ruleset 501" ]
      )
    end

    it "records that admins are not held to either source" do
      expect(result["classic"]).to eq("state" => "present", "enforce_admins" => false)
      expect(result["effective_for_admins"]).to include("pull_request" => false, "required_approvals" => 0,
                                                        "sources" => [])
    end

    it "lists each ruleset with its enforcement" do
      expect(result["rulesets"]["in_force"].map { |ruleset| ruleset.values_at("id", "name", "enforcement") })
        .to eq([ [ 501, "Org baseline", "active" ], [ 502, "Trial: three reviewers", "evaluate" ] ])
    end
  end

  context "with rulesets only, read by a token without admin rights" do
    subject(:result) { protection("rulesets_only") }

    it "reports the rulesets and lists what could not be read, never calling classic protection absent" do
      expect(result).to include("status" => "protected", "complete" => false)
      expect(result["classic"]).to eq("state" => "not_readable")
      expect(result["effective"]).to include("pull_request" => true, "required_approvals" => 0,
                                             "status_checks" => [ "buildkite/rails" ])
      expect(result["not_readable"].map { |entry| entry.values_at("part", "permission") }).to eq(
        [ [ "classic branch protection", "Administration: read" ],
          [ "bypass actors of ruleset 3329369", "Administration: read" ],
          [ "bypass actors of ruleset 26563915", "Administration: read" ] ]
      )
    end

    it "does not guess what binds admins when bypass actors are hidden" do
      expect(result["effective_for_admins"]).to be_nil
    end
  end

  context "with nothing configured" do
    it "is unprotected and complete" do
      expect(protection("unprotected")).to include(
        "status" => "unprotected", "complete" => true, "classic" => { "state" => "absent" },
        "effective" => nil, "not_readable" => []
      )
    end
  end

  context "when the plan cannot enforce protection" do
    it "is unprotected, and says why" do
      result = protection("plan_unavailable")

      expect(result).to include("status" => "unprotected", "complete" => true)
      expect(result["classic"]).to eq("state" => "unavailable_on_plan")
      expect(result["rulesets"]["state"]).to eq("unavailable_on_plan")
    end
  end

  context "when the token lacks Administration: read" do
    it "reports not readable with the permission GitHub names, never unprotected" do
      result = protection("insufficient_permission")

      expect(result).to include("status" => "not_readable", "complete" => false)
      expect(result["not_readable"]).to eq(
        [ { "part" => "classic branch protection", "status" => 403, "permission" => "Administration: read",
            "message" => "Resource not accessible by personal access token" } ]
      )
    end
  end

  context "when a ruleset named by the branch rules is not visible" do
    it "keeps its rules and marks its bypass actors unreadable" do
      stub_github("repos/acme/shop/branches/main/protection", status: 404,
                                                              body: { "message" => "Branch not protected" })
      stub_github("repos/acme/shop/rules/branches/main", query: { "per_page" => 100 }, body: [
                    { "type" => "pull_request", "ruleset_id" => 9, "ruleset_source" => "acme",
                      "ruleset_source_type" => "Organization",
                      "parameters" => { "required_approving_review_count" => 1 } }
                  ])
      stub_github("repos/acme/shop/rulesets/9", query: { "includes_parents" => true }, status: 404,
                                                body: { "message" => "Not Found" })

      result = described_class.new(client, "acme/shop", "main").as_json

      expect(result["effective"]).to include("required_approvals" => 1)
      expect(result["rulesets"]["in_force"].first).to include("name" => nil, "enforcement" => "active")
      expect(result["not_readable"].first).to include("part" => "bypass actors of ruleset 9", "status" => 404)
    end
  end

  it "escapes a branch name that holds a slash" do
    stub_github("repos/acme/shop/branches/release%2F1.0/protection", status: 404,
                                                                     body: { "message" => "Branch not protected" })
    stub_github("repos/acme/shop/rules/branches/release%2F1.0", query: { "per_page" => 100 }, body: [])

    expect(described_class.new(client, "acme/shop", "release/1.0").as_json["status"]).to eq("unprotected")
  end

  it "lets an unexpected failure through rather than reading it as absent" do
    stub_github("repos/acme/shop/branches/main/protection", status: 422, body: { "message" => "Validation Failed" })

    expect { described_class.new(client, "acme/shop", "main").as_json }
      .to raise_error(Varydn::Audit::Github::HTTPError, /422/)
  end
end
