RSpec.describe Varydn::Audit::AgentSignals do
  subject(:signals) { described_class.default }

  def fired(pull)
    signals.for(pull).map { |signal| [ signal.signal, signal.strength, signal.agent ] }
  end

  describe "bot_actor (strong)" do
    it "fires for a bot that opened the pull request, naming a known agent" do
      pull = build_pull(author: "Copilot", author_type: "Bot")

      expect(fired(pull)).to eq([ %w[bot_actor strong github_copilot] ])
      expect(signals.for(pull).first.evidence).to eq("Copilot opened the pull request")
    end

    it "fires for a bot that authored or committed a commit, even an unknown one" do
      commit = build_commit(sha: "abc1234#{"0" * 33}", author: "helper[bot]", author_type: "User")

      expect(signals.for(build_pull(commits: [ commit ])).map(&:evidence))
        .to eq([ "helper[bot] authored commit abc1234" ])
      expect(fired(build_pull(commits: [ commit ]))).to eq([ [ "bot_actor", "strong", nil ] ])
    end

    it "does not fire for people or for dependency automation" do
      renovate = build_pull(author: "renovate[bot]", author_type: "Bot",
                            commits: [ build_commit(author: "renovate[bot]", author_type: "Bot") ])

      expect(fired(build_pull)).to be_empty
      expect(fired(renovate)).to be_empty
    end
  end

  describe "co_author_trailer (weak)" do
    it "fires on a Co-authored-by trailer with an agent's address, in any case" do
      trailer = { "key" => "Co-Authored-By", "value" => "Claude Opus 5.5 <noreply@anthropic.com>" }
      pull = build_pull(commits: [ build_commit(sha: "abc1234#{"0" * 33}", trailers: [ trailer ]) ])

      expect(fired(pull)).to eq([ %w[co_author_trailer weak claude_code] ])
      expect(signals.for(pull).first.evidence)
        .to eq("commit abc1234: Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>")
    end

    it "does not fire for a person, or for an agent's address in another trailer" do
      trailers = [ { "key" => "Co-authored-by", "value" => "Pat Doe <pat@acme.test>" },
                   { "key" => "Reviewed-by", "value" => "Claude <noreply@anthropic.com>" } ]

      expect(fired(build_pull(commits: [ build_commit(trailers:) ]))).to be_empty
    end
  end

  describe "branch_prefix (weak)" do
    it "fires on an agent's branch prefix" do
      expect(fired(build_pull(head_ref: "codex/fix-login"))).to eq([ %w[branch_prefix weak openai_codex] ])
    end

    it "does not fire on a prefix in the middle of a name" do
      expect(fired(build_pull(head_ref: "fix/claude/notes"))).to be_empty
    end
  end

  describe "body_marker (weak)" do
    it "fires on an agent's marker in the description" do
      pull = build_pull(body: "Fixes the bug.\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)")

      expect(fired(pull)).to eq([ %w[body_marker weak claude_code] ])
    end

    it "does not fire on a description that only mentions an agent" do
      expect(fired(build_pull(body: "Tried Claude Code on this, wrote it by hand in the end."))).to be_empty
    end
  end

  it "lists strong signals first, then weak, once each" do
    trailer = { "key" => "Co-authored-by", "value" => "Claude <noreply@anthropic.com>" }
    pull = build_pull(author: "claude[bot]", author_type: "Bot", head_ref: "claude/x",
                      commits: [ build_commit(trailers: [ trailer ]), build_commit(trailers: [ trailer ]) ])

    expect(fired(pull)).to eq([ %w[bot_actor strong claude_code], %w[branch_prefix weak claude_code],
                                %w[co_author_trailer weak claude_code] ])
  end

  it "summarizes involvement without claiming authorship" do
    involvement = signals.involvement(build_pull(head_ref: "cursor/tidy"))

    expect(involvement).to include("status" => "detected", "agents" => [ "cursor" ])
    expect(JSON.generate(involvement)).not_to match(/authored by|wrote/i)
    expect(signals.involvement(build_pull)).to eq("status" => "none_detected", "agents" => [], "signals" => [])
  end

  it "names an agent from its id" do
    expect(signals.name_of("claude_code")).to eq("Claude Code")
    expect(signals.name_of("unknown")).to be_nil
  end

  describe "against recorded pull requests" do
    def recorded(name)
      collection, = fixture_collection(name)
      collection.merged_pulls.to_h { |pull| [ pull.number, signals.involvement(pull) ] }
    end

    it "finds exactly the rails/rails pull requests whose commits carry Claude trailers" do
      detected = recorded("merged_pulls_by_date").select { |_number, entry| entry["status"] == "detected" }

      expect(detected.keys).to contain_exactly(56_295, 59_180, 60_198)
      expect(detected.values.flat_map { |entry| entry["signals"].map { |signal| signal["signal"] } }.uniq)
        .to eq([ "co_author_trailer" ])
    end

    it "treats renovate as automation, not an agent" do
      expect(recorded("merged_pulls_paginated")[42_204]["status"]).to eq("none_detected")
    end
  end

  it "loads a vocabulary every agent of which has every key" do
    vocabulary = YAML.safe_load_file(described_class::PATH)

    vocabulary["agents"].each_value do |agent|
      expect(agent.keys).to contain_exactly("name", "logins", "trailer_emails", "branch_prefixes", "body_markers")
    end
  end
end
