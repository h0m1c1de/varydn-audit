# Builds the inputs the governance checks read: a repository on disk and
# GitHub's answers as Collection#as_json gives them.
module GovernanceHelpers
  STRICT = {
    "pull_request" => true, "required_approvals" => 1, "code_owner_review" => true,
    "dismiss_stale_reviews" => true, "last_push_approval" => false, "status_checks" => [ "test" ],
    "strict_status_checks" => true, "sources" => [ "classic" ]
  }.freeze
  CLASSIC_UNREADABLE = {
    "part" => "classic branch protection", "status" => 403, "permission" => "Administration: read",
    "message" => "Resource not accessible by integration"
  }.freeze

  def write_file(relative, contents = "")
    governance_root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  def protected_by(requiring: {}, for_admins: :same, bypass_actors: [], not_readable: [], pulls: [])
    effective = STRICT.merge(requiring)
    protection = {
      "branch" => "main", "status" => "protected", "complete" => not_readable.empty?,
      "classic" => { "state" => "present" }, "rulesets" => { "state" => "absent", "in_force" => [] },
      "effective" => effective, "effective_for_admins" => for_admins == :same ? effective : for_admins,
      "bypass_actors" => bypass_actors, "not_readable" => not_readable
    }
    github_answer(protection, pulls)
  end

  def unprotected(plan: false, pulls: [])
    github_answer(empty_protection("unprotected", plan ? "unavailable_on_plan" : "absent", []), pulls)
  end

  def unreadable_protection(pulls: [])
    github_answer(empty_protection("not_readable", "not_readable", [ CLASSIC_UNREADABLE ]), pulls)
  end

  def not_read
    Varydn::Audit::Github::Collection.skipped("--no-github was given")
  end

  def governance_result(check, github)
    subject = Varydn::Audit::Subject.new(Varydn::Audit::Repository.new(governance_root), github:)
    Varydn::Audit::Governance.new(subject, checks: [ check ]).results.first
  end

  private

  def empty_protection(status, classic_state, not_readable)
    {
      "branch" => "main", "status" => status, "complete" => not_readable.empty?,
      "classic" => { "state" => classic_state }, "rulesets" => { "state" => "absent", "in_force" => [] },
      "effective" => nil, "effective_for_admins" => nil, "bypass_actors" => [], "not_readable" => not_readable
    }
  end

  def github_answer(protection, pulls)
    answer = {
      "status" => "evaluated", "repository" => "acme/clinic", "visibility" => "private", "default_branch" => "main",
      "branch_protection" => protection, "merged_pulls" => { "status" => "evaluated", "pulls" => [] }
    }
    Struct.new(:as_json, :merged_pulls).new(answer, pulls)
  end
end

RSpec.configure { |config| config.include GovernanceHelpers }
