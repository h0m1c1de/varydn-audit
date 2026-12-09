RSpec.describe Varydn::Audit::Governance do
  around do |example|
    Dir.mktmpdir("varydn-audit-governance") do |directory|
      @governance_root = Pathname(directory)
      example.run
    end
  end

  attr_reader :governance_root

  let(:governance) { Varydn::Audit::Governance }
  let(:policy) { "app/policies/patient_policy.rb" }

  before { write_file(policy, "class PatientPolicy; end\n") }

  def sole(findings)
    expect(findings.size).to eq(1)
    findings.first
  end

  def claude_pull(number: 7, files: [ policy ], reviews: [])
    trailer = { "key" => "Co-authored-by", "value" => "Claude <noreply@anthropic.com>" }
    build_pull(number:, files:, reviews:, commits: [ build_commit(trailers: [ trailer ]) ])
  end

  let(:ids) do
    %w[
      sensitive_path_unowned code_owner_review_not_required no_required_approvals bot_approval_observed
      admin_bypass observed_agent_sensitive_unreviewed stale_approvals_not_dismissed
      no_required_status_checks agent_shell_without_deny
    ]
  end

  it "runs every check and reports each one's status in the report's shape" do
    subject = Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(governance_root), github: not_read)
    results = described_class.new(subject).as_json

    expect(results.map { |result| result["id"] }).to eq(ids)
    expect(results.map { |result| result.slice("status", "findings") }.uniq)
      .to include({ "status" => "not_evaluated", "findings" => 0 })
  end

  it "never passes a protection check when GitHub was not read" do
    checks = [ governance::NoRequiredApprovals, governance::NoRequiredStatusChecks, governance::AdminBypass,
               governance::StaleApprovalsKept, governance::BotApprovalObserved, governance::AgentChangeUnreviewed ]

    checks.each do |check|
      expect(governance_result(check, not_read)).to have_attributes(status: "not_evaluated",
                                                                    reason: "--no-github was given")
    end
  end

  it "refuses an unknown status" do
    expect { governance::Result.new(id: "x", title: "X", status: "skipped") }.to raise_error(ArgumentError)
  end

  describe "sensitive_path_unowned" do
    let(:check) { governance::SensitivePathUnowned }

    it "fails per category, naming the file and why, when there is no CODEOWNERS" do
      result = governance_result(check, not_read)

      expect(result.status).to eq("failed")
      expect(sole(result.findings)).to have_attributes(
        rule_id: "governance.sensitive_path_unowned", severity: "high", file: policy,
        excerpt: "A PR from an AI coding agent touching `#{policy}` (Authorization) would request no owner's " \
                 "review, because the repository has no CODEOWNERS file."
      )
      expect(sole(result.findings).evidence).to include("sensitive_category" => "authz", "unowned_count" => 1)
    end

    it "names a different example file for each category where it can" do
      write_file("Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n  specs:\n    pundit (2.4.0)\n    " \
                                 "stripe (13.3.0)\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n  pundit\n  stripe\n")
      write_file("app/controllers/charges_controller.rb", "authorize :charge\nStripe::Charge.create\n")
      write_file("app/services/refund.rb", "Stripe::Refund.create\n")

      findings = governance_result(check, not_read).findings

      expect(findings.to_h { |finding| [ finding.evidence["sensitive_category"], finding.file ] }).to eq(
        "authz" => "app/controllers/charges_controller.rb", "payments" => "app/services/refund.rb"
      )
      expect(findings.map(&:excerpt)).to all(match(/\((Authorization|Payments)\)/))
    end

    it "fails when the last matching rule leaves the file without owners" do
      write_file(".github/CODEOWNERS", "* @acme/everyone\napp/policies/\n")

      expect(sole(governance_result(check, not_read).findings).excerpt)
        .to end_with("because no rule in .github/CODEOWNERS names an owner for it.")
    end

    it "passes when every sensitive file has an owner" do
      write_file(".github/CODEOWNERS", "/app/policies/ @acme/security\n")

      expect(governance_result(check, not_read).status).to eq("passed")
    end

    it "does not apply without sensitive files" do
      governance_root.join(policy).delete

      expect(governance_result(check, not_read).status).to eq("not_applicable")
    end
  end

  describe "code_owner_review_not_required" do
    let(:check) { governance::CodeOwnerReviewNotRequired }

    before { write_file(".github/CODEOWNERS", "/app/policies/ @acme/security\n") }

    it "fails when CODEOWNERS only requests review" do
      result = governance_result(check, protected_by(requiring: { "code_owner_review" => false }))

      expect(sole(result.findings)).to have_attributes(file: "github:branches/main", severity: "high")
      expect(sole(result.findings).evidence["scenario"])
        .to eq("A PR from an AI coding agent touching `#{policy}` would merge without its code owners' review, " \
               "because main does not require code owner review; .github/CODEOWNERS only requests it.")
    end

    it "passes when code owner review is required" do
      expect(governance_result(check, protected_by).status).to eq("passed")
    end

    it "could not evaluate when classic protection is unreadable and no readable source requires it" do
      result = governance_result(check, unreadable_protection)

      expect(result).to have_attributes(
        status: "not_evaluated",
        reason: "classic branch protection is not readable with this token (needs Administration: read)"
      )
    end

    it "does not apply without CODEOWNERS" do
      governance_root.join(".github/CODEOWNERS").delete

      github = protected_by(requiring: { "code_owner_review" => false })

      expect(governance_result(check, github).status).to eq("not_applicable")
    end
  end

  describe "no_required_approvals" do
    let(:check) { governance::NoRequiredApprovals }

    def why(github)
      sole(governance_result(check, github).findings).excerpt[/because (.*)\.\z/, 1]
    end

    it "fails as critical, saying why, for each way review is missing" do
      expect(sole(governance_result(check, unprotected).findings).severity).to eq("critical")
      expect(why(unprotected)).to eq("main has no branch protection rule or ruleset")
      expect(why(unprotected(plan: true)))
        .to eq("GitHub's plan does not enforce protection on this private repository")
      expect(why(protected_by(requiring: { "pull_request" => false, "required_approvals" => 0 })))
        .to eq("main does not require a pull request, so a push reaches it directly")
      expect(why(protected_by(requiring: { "required_approvals" => 0 })))
        .to eq("main requires a pull request but no approving review")
    end

    it "names the agent seen in merged pull requests" do
      excerpt = sole(governance_result(check, unprotected(pulls: [ claude_pull ])).findings).excerpt

      expect(excerpt).to start_with("A change from Claude Code to `#{policy}` would reach main with zero human reviews")
    end

    it "names the agent the repository configures when none was seen" do
      write_file("CLAUDE.md", "# Project\n")

      expect(sole(governance_result(check, unprotected).findings).excerpt).to start_with("A change from Claude Code")
    end

    it "passes when an approval is required" do
      expect(governance_result(check, protected_by).status).to eq("passed")
    end

    it "could not evaluate, never fails, when the protection is unreadable" do
      expect(governance_result(check, unreadable_protection).status).to eq("not_evaluated")
    end

    it "passes on a readable ruleset even when classic protection is unreadable" do
      github = protected_by(not_readable: [ GovernanceHelpers::CLASSIC_UNREADABLE ])

      expect(governance_result(check, github).status).to eq("passed")
    end
  end

  describe "bot_approval_observed" do
    let(:check) { governance::BotApprovalObserved }

    it "fails per bot, listing the pull requests it approved" do
      bot = build_review(reviewer: "approver[bot]", reviewer_type: "Bot")
      pulls = [ build_pull(number: 3, reviews: [ bot ]), build_pull(number: 5, reviews: [ bot ]) ]
      result = governance_result(check, protected_by(pulls:))

      expect(sole(result.findings)).to have_attributes(file: "github:pulls/3", severity: "high")
      expect(sole(result.findings).excerpt).to start_with("approver[bot] approved #3 and 1 more, so a PR from")
      expect(sole(result.findings).evidence).to include("bot" => "approver[bot]", "pull_requests" => [ 3, 5 ])
    end

    it "passes when only people approved" do
      pulls = [ build_pull(reviews: [ build_review(reviewer: "reviewer") ]) ]

      expect(governance_result(check, protected_by(pulls:)))
        .to have_attributes(status: "passed", reason: "No bot approved any of 1 merged pull request")
    end
  end

  describe "admin_bypass" do
    let(:check) { governance::AdminBypass }

    it "fails when the requirements do not bind admins, naming what they skip" do
      for_admins = GovernanceHelpers::STRICT.merge("pull_request" => false, "required_approvals" => 0,
                                                   "code_owner_review" => false, "status_checks" => [])
      result = governance_result(check, protected_by(for_admins:))

      expect(sole(result.findings).excerpt).to include(
        "without a pull request, approving reviews, code owner review, status checks"
      )
      expect(sole(result.findings).evidence["weaker_for_admins"])
        .to eq(%w[pull_request required_approvals code_owner_review status_checks])
    end

    it "fails per app or team that may bypass, but not for a named person" do
      actors = [ { "source" => "ruleset 501", "type" => "Integration", "id" => 42, "mode" => "always" },
                 { "source" => "classic", "type" => "Team", "name" => "release" },
                 { "source" => "classic", "type" => "User", "name" => "oncall" } ]
      result = governance_result(check, protected_by(bypass_actors: actors))

      expect(result.findings.map(&:excerpt)).to contain_exactly(
        start_with("The GitHub App 42 may bypass ruleset 501"), start_with("The team release may bypass classic")
      )
    end

    it "passes when admins are bound and no app or team may bypass" do
      expect(governance_result(check, protected_by).status).to eq("passed")
    end

    it "could not evaluate when who may bypass is unreadable" do
      hidden = { "part" => "bypass list of ruleset 501", "status" => 200, "permission" => "Administration: read",
                 "message" => "GitHub omits bypass actors for this token" }
      result = governance_result(check, protected_by(for_admins: nil, not_readable: [ hidden ]))

      expect(result).to have_attributes(
        status: "not_evaluated",
        reason: "bypass list of ruleset 501 is not readable with this token (needs Administration: read)"
      )
    end

    it "could not evaluate when the protection is unreadable, and does not apply when there is none" do
      expect(governance_result(check, unreadable_protection).status).to eq("not_evaluated")
      expect(governance_result(check, unprotected).status).to eq("not_applicable")
    end
  end

  describe "observed_agent_sensitive_unreviewed" do
    let(:check) { governance::AgentChangeUnreviewed }

    it "fails for an agent's merged change to a sensitive file that no other human approved" do
      self_approved = build_review(reviewer: "dev")
      result = governance_result(check, protected_by(pulls: [ claude_pull(reviews: [ self_approved ]) ]))

      expect(sole(result.findings)).to have_attributes(file: "github:pulls/7", severity: "critical")
      expect(sole(result.findings).excerpt).to eq(
        "#7, with signals of Claude Code, merged a change to `#{policy}` with no approval from a human " \
        "other than its author."
      )
    end

    it "passes when a human approved it, it touched nothing sensitive, or no agent was involved" do
      pulls = [ claude_pull(number: 1, reviews: [ build_review(reviewer: "lead") ]),
                claude_pull(number: 2, files: [ "README.md" ]), build_pull(number: 3, files: [ policy ]) ]

      expect(governance_result(check, protected_by(pulls:)))
        .to have_attributes(status: "passed", reason: "Reviewed 3 merged pull requests")
    end

    it "passes when the human who approved an agent's pull request also pushed a fix to it" do
      agent_commit = build_commit(sha: "a" * 40, author: "claude[bot]", author_type: "Bot")
      fix = build_commit(sha: "b" * 40, author: "lead")
      pull = build_pull(number: 4, author: "claude[bot]", files: [ policy ], commits: [ agent_commit, fix ],
                        reviews: [ build_review(reviewer: "lead", commit_id: "a" * 40) ])

      expect(governance_result(check, protected_by(pulls: [ pull ])).status).to eq("passed")
    end

    it "fails when the only approver ran the agent in their own commit" do
      trailer = { "key" => "Co-authored-by", "value" => "Claude <noreply@anthropic.com>" }
      pull = build_pull(number: 5, author: "sam", files: [ policy ],
                        commits: [ build_commit(author: "lead", trailers: [ trailer ]) ],
                        reviews: [ build_review(reviewer: "lead") ])

      expect(sole(governance_result(check, protected_by(pulls: [ pull ])).findings).file).to eq("github:pulls/5")
    end
  end

  describe "stale_approvals_not_dismissed" do
    let(:check) { governance::StaleApprovalsKept }

    it "fails when approvals survive later pushes" do
      github = protected_by(requiring: { "dismiss_stale_reviews" => false, "last_push_approval" => false })

      expect(sole(governance_result(check, github).findings).excerpt)
        .to start_with("A PR from an AI coding agent could be approved, then pushed to again")
    end

    it "passes when stale approvals are dismissed or the last push needs approval" do
      expect(governance_result(check, protected_by).status).to eq("passed")
      last_push = protected_by(requiring: { "dismiss_stale_reviews" => false, "last_push_approval" => true })

      expect(governance_result(check, last_push).status).to eq("passed")
    end

    it "does not apply when no approval is required, and could not evaluate when that is unreadable" do
      no_approvals = protected_by(requiring: { "required_approvals" => 0 })

      expect(governance_result(check, no_approvals).status).to eq("not_applicable")
      expect(governance_result(check, unreadable_protection).status).to eq("not_evaluated")
    end
  end

  describe "no_required_status_checks" do
    let(:check) { governance::NoRequiredStatusChecks }

    it "fails when no status check is required" do
      result = governance_result(check, protected_by(requiring: { "status_checks" => [] }))

      expect(sole(result.findings)).to have_attributes(severity: "medium", file: "github:branches/main")
      expect(sole(result.findings).excerpt).to end_with("because main requires no status checks.")
    end

    it "passes when a status check is required, and could not evaluate when unreadable" do
      expect(governance_result(check, protected_by).status).to eq("passed")
      expect(governance_result(check, unreadable_protection).status).to eq("not_evaluated")
    end
  end

  describe "agent_shell_without_deny" do
    let(:check) { governance::AgentShellWithoutDeny }

    def settings(allow: [], deny: [], mode: nil)
      permissions = { "allow" => allow, "deny" => deny }
      permissions["defaultMode"] = mode if mode
      write_file(".claude/settings.json", JSON.generate("permissions" => permissions))
    end

    it "fails when the shell is unrestricted and no deny rule names a sensitive file" do
      settings(allow: [ "Bash(*)" ], deny: [ "Read(./.env)" ])
      result = governance_result(check, not_read)

      expect(sole(result.findings)).to have_attributes(file: policy, severity: "high")
      expect(sole(result.findings).evidence).to include("sensitive_category" => "authz", "undenied_files" => [ policy ])
    end

    it "fails under bypassPermissions too" do
      settings(mode: "bypassPermissions")

      expect(governance_result(check, not_read).status).to eq("failed")
    end

    it "passes when an Edit deny covers the sensitive files" do
      settings(allow: [ "Bash" ], deny: [ "Edit(./app/policies/*)" ])

      expect(governance_result(check, not_read).status).to eq("passed")
    end

    it "passes when the shell is restricted" do
      settings(allow: [ "Bash(bin/rails test:*)" ])

      expect(governance_result(check, not_read).status).to eq("passed")
    end

    it "does not apply without Claude Code settings" do
      expect(governance_result(check, not_read).status).to eq("not_applicable")
    end
  end

  describe "against recorded GitHub answers" do
    def assess(fixture)
      collection, client = fixture_collection(fixture)
      Varydn::Audit::Assessment.new(governance_root, checks: Varydn::Audit.checks, github: collection).run.as_json
    ensure
      client&.close
    end

    def statuses(report)
      report.fetch("checks").to_h { |result| [ result["id"], result["status"] ] }
    end

    it "reports every check in a report the schema accepts" do
      require "json_schemer"
      schema = JSONSchemer.schema(Pathname(__dir__).join("../../../data/report.schema.json").expand_path)
      report = assess("protected")

      expect(schema.validate(report).map { |error| error["error"] }).to be_empty
      expect(report["checks"].size).to eq(9)
      expect(report["findings"].map { |finding| finding["rule_id"] }).to include("governance.sensitive_path_unowned")
    end

    it "could not evaluate the protection checks when the token cannot read protection" do
      expect(statuses(assess("insufficient_permission"))).to include(
        "no_required_approvals" => "not_evaluated", "no_required_status_checks" => "not_evaluated",
        "admin_bypass" => "not_evaluated"
      )
    end

    it "fails the protection checks on an unprotected branch" do
      expect(statuses(assess("unprotected"))).to include(
        "no_required_approvals" => "failed", "no_required_status_checks" => "failed", "admin_bypass" => "not_applicable"
      )
    end
  end
end
