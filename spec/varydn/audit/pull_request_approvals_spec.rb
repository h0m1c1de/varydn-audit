RSpec.describe Varydn::Audit::PullRequestApprovals do
  let(:first_commit) { build_commit(sha: "a" * 40, author: "agent-dev") }
  let(:last_commit) { build_commit(sha: "b" * 40, author: "agent-dev") }

  def approvals_for(reviews, author: "agent-dev", commits: [ first_commit, last_commit ])
    described_class.new(build_pull(author:, commits:, reviews:), agent_signals: Varydn::Audit::AgentSignals.default)
  end

  def classes(approvals)
    approvals.approvals.map { |approval| [ approval.reviewer, approval.approver_class ] }
  end

  it "classifies a person as human" do
    approvals = approvals_for([ build_review(reviewer: "pat", commit_id: "b" * 40) ])

    expect(classes(approvals)).to eq([ %w[pat human] ])
    expect(approvals).to be_human
    expect(approvals).to be_current_human
  end

  it "classifies an automated account as bot" do
    approvals = approvals_for([ build_review(reviewer: "approver[bot]", reviewer_type: "Bot", commit_id: "b" * 40),
                                build_review(reviewer: "Copilot", reviewer_type: "Bot", commit_id: "b" * 40, id: 2) ])

    expect(classes(approvals)).to eq([ %w[Copilot bot], %w[approver[bot] bot] ])
    expect(approvals.bot_approvers).to eq([ "Copilot", "approver[bot]" ])
    expect(approvals).not_to be_human
  end

  it "classifies the pull request's author as self" do
    approvals = approvals_for([ build_review(reviewer: "agent-dev", commit_id: "b" * 40) ])

    expect(classes(approvals)).to eq([ %w[agent-dev self] ])
    expect(approvals).not_to be_human
  end

  it "classifies a commit author whose commit credits an agent as self" do
    trailers = [ { "key" => "Co-Authored-By", "value" => "Claude <noreply@anthropic.com>" } ]
    commits = [ build_commit(sha: "a" * 40, author: "pat", trailers:), last_commit ]
    approvals = approvals_for([ build_review(reviewer: "pat", commit_id: "b" * 40) ], author: "sam", commits:)

    expect(classes(approvals)).to eq([ %w[pat self] ])
    expect(approvals).not_to be_human
  end

  it "counts a contributor's approval of someone else's pull request as a human review" do
    agent_commit = build_commit(sha: "a" * 40, author: "claude[bot]", author_type: "Bot")
    fix = build_commit(sha: "b" * 40, author: "pat")
    approvals = approvals_for([ build_review(reviewer: "pat", commit_id: "a" * 40) ],
                              author: "claude[bot]", commits: [ agent_commit, fix ])

    expect(classes(approvals)).to eq([ %w[pat contributor] ])
    expect(approvals).to be_human
    expect(approvals).not_to be_current_human
    expect(approvals.stale.map(&:reviewer)).to eq([ "pat" ])
  end

  it "marks an approval of an earlier commit as predating the last commit" do
    approvals = approvals_for([ build_review(reviewer: "pat", commit_id: "a" * 40) ])

    expect(approvals.stale.map(&:reviewer)).to eq([ "pat" ])
    expect(approvals).to be_human
    expect(approvals).not_to be_current_human
  end

  it "reads each reviewer's latest decision, ignoring comments" do
    approvals = approvals_for([
                                build_review(reviewer: "pat", commit_id: "b" * 40,
                                             submitted_at: "2026-12-01T01:00:00Z"),
                                build_review(reviewer: "pat", state: "COMMENTED", submitted_at: "2026-12-01T02:00:00Z"),
                                build_review(reviewer: "lee", commit_id: "b" * 40,
                                             submitted_at: "2026-12-01T01:00:00Z"),
                                build_review(reviewer: "lee", state: "DISMISSED", submitted_at: "2026-12-01T03:00:00Z"),
                                build_review(reviewer: "kim", state: "CHANGES_REQUESTED",
                                             submitted_at: "2026-12-01T01:00:00Z"),
                                build_review(reviewer: "kim", commit_id: "b" * 40, submitted_at: "2026-12-01T04:00:00Z")
                              ])

    expect(classes(approvals)).to eq([ %w[pat human], %w[kim human] ])
  end

  it "answers no human approval for a pull request with none" do
    approvals = approvals_for([])

    expect(approvals.approvals).to be_empty
    expect(approvals).not_to be_human
  end
end
